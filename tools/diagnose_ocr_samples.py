"""Read-only diagnosis of the worst OCR samples from a benchmark results.json.

For the N worst samples of one condition it:
  1. classifies the character-level errors (heuristic, see classify_errors);
  2. for the first M of them, re-runs the pipeline step by step and prints the
     detector boxes, each box size, the targetW chosen by prepare_line_tensor
     (unclamped and clamped at 1024), the decoder token count, and whether the
     greedy decoder stopped on <eos> or on the max-step limit.

It imports the runner functions only; it does not change any pipeline code.

Usage:
    python tools/diagnose_ocr_samples.py --results out/baseline-paired/results_baseline-paired.json \
        --manifest datasets/ocr_eval/synthetic_vi/manifest.json --condition clear --worst 10 --traced 3
"""

from __future__ import annotations

import argparse
import difflib
import json
import os
import statistics
import sys
from collections import Counter

import numpy as np
from PIL import Image

from ocr_benchmark_runner import (
    _EOS_ID,
    _SOS_ID,
    OcrBenchmarkRunner,
    decode_token_ids,
    extract_line_boxes,
    prepare_line_tensor,
    preprocess_page,
)
from ocr_metrics import VIETNAMESE_LETTERS, normalize_vi_text, strip_tone, vietnamese_char_report

_TARGET_W_MAX = 1024
_INK_THRESHOLD = 35.0


def classify_errors(ground_truth: str, prediction: str) -> list[str]:
    """Heuristic labels for one sample. Labels are not exclusive; the first one is the main one.

    - "deleted line": the prediction has fewer lines than the ground truth (or nothing at all).
    - "deleted tail": the prediction is a prefix of the ground truth, or only the end is missing.
    - "missing diacritics": equal after removing the five tone marks (strip_tone keeps hat and breve),
      but not equal as written, i.e. a wrong or missing tone mark.
    - "extra text": the prediction is longer than the ground truth and has characters the ground truth lacks.
    - "wrong word": substitutions between letters remain after the above checks.
    """
    gt = normalize_vi_text(ground_truth)
    pred = normalize_vi_text(prediction)
    labels: list[str] = []
    if not pred:
        return ["deleted line"]
    if gt == pred:
        return ["exact"]

    gt_lines = len([ln for ln in gt.split("\n") if ln.strip()])
    pred_lines = len([ln for ln in pred.split("\n") if ln.strip()])
    if pred_lines < gt_lines:
        labels.append("deleted line")

    ops = difflib.SequenceMatcher(None, gt, pred, autojunk=False).get_opcodes()
    deleted = sum(i2 - i1 for tag, i1, i2, _, _ in ops if tag == "delete")
    inserted = sum(j2 - j1 for tag, _, _, j1, j2 in ops if tag in ("insert", "replace"))
    last_tag, _, last_i2, _, _ = ops[-1]
    if gt.startswith(pred) and len(pred) < len(gt):
        labels.append("deleted tail")
    elif last_tag == "delete" and last_i2 == len(gt) and deleted >= 3:
        labels.append("deleted tail")

    if "".join(strip_tone(ch) for ch in gt) == "".join(strip_tone(ch) for ch in pred):
        labels.append("missing diacritics")
    if inserted > 0 and len(pred) > len(gt) and any(ch not in gt for ch in pred):
        labels.append("extra text")
    if any(tag == "replace" for tag, *_ in ops) and "missing diacritics" not in labels:
        labels.append("wrong word")
    if not labels and any(tag != "equal" for tag, *_ in ops):
        labels.append("wrong word")
    return labels or ["other"]


def _is_all_caps(text: str) -> bool:
    return text == text.upper() and any(ch.isalpha() for ch in text)


def deletion_split(records: list[dict]) -> dict:
    """Count deleted reference characters, split by whether the ground truth is all caps.

    Uses the same normalisation and character alignment as the summary tables.
    """
    split = {
        "all_caps_records": 0,
        "other_records": 0,
        "deleted_all_caps": Counter(),
        "deleted_other": Counter(),
    }
    for rec in records:
        gt = str(rec.get("ground_truth", ""))
        pred = str(rec.get("prediction", ""))
        caps = _is_all_caps(gt)
        split["all_caps_records" if caps else "other_records"] += 1
        gt_norm = normalize_vi_text(gt)
        pred_norm = normalize_vi_text(pred)
        ops = difflib.SequenceMatcher(None, gt_norm, pred_norm, autojunk=False).get_opcodes()
        bucket = split["deleted_all_caps"] if caps else split["deleted_other"]
        for tag, i1, i2, _, _ in ops:
            if tag == "delete":
                bucket.update(gt_norm[i1:i2])
    return split


def length_profile(records: list[dict]) -> list[dict]:
    """Per condition: reference and predicted lengths in characters (after normalisation)."""
    by_cond: dict[str, list[tuple[int, int]]] = {}
    for rec in records:
        gt_len = len(normalize_vi_text(str(rec.get("ground_truth", ""))))
        pred_len = len(normalize_vi_text(str(rec.get("prediction", ""))))
        by_cond.setdefault(str(rec.get("condition", "")), []).append((gt_len, pred_len))
    rows: list[dict] = []
    for cond, pairs in by_cond.items():
        gts = [g for g, _ in pairs]
        preds = [p for _, p in pairs]
        ratios = [p / g for g, p in pairs if g > 0]
        rows.append(
            {
                "condition": cond,
                "n": len(pairs),
                "mean_gt": sum(gts) / len(gts),
                "mean_pred": sum(preds) / len(preds),
                "min_gt": min(gts),
                "max_gt": max(gts),
                "min_pred": min(preds),
                "max_pred": max(preds),
                "mean_ratio": sum(ratios) / len(ratios) if ratios else 0.0,
                "corr_gt_pred": statistics.correlation(gts, preds) if len(pairs) >= 3 and len(set(gts)) > 1 and len(set(preds)) > 1 else None,
            }
        )
    return rows


def summarize(results_path: str, manifest_path: str) -> str:
    """Markdown tables for the paired baseline: paired per condition, long_line and letters separately."""
    with open(results_path, encoding="utf-8") as f:
        records = [r for r in json.load(f)["records"] if r.get("status") == "ok"]
    with open(manifest_path, encoding="utf-8") as f:
        group_of = {e["id"]: e.get("group", "") for e in json.load(f)}

    def _micro(rows: list[dict]) -> tuple[float, float, float]:
        cer_edits = sum(int(r["raw_char_edits"]) for r in rows)
        cer_ref = sum(int(r["ref_chars"]) for r in rows)
        wer_edits = sum(int(r["raw_word_edits"]) for r in rows)
        wer_ref = sum(int(r["ref_words"]) for r in rows)
        exact = sum(1 for r in rows if r.get("exact_match"))
        return (
            100.0 * cer_edits / max(1, cer_ref),
            100.0 * wer_edits / max(1, wer_ref),
            100.0 * exact / max(1, len(rows)),
        )

    paired = [r for r in records if group_of.get(r["id"]) == "paired"]
    others = {g: [r for r in records if group_of.get(r["id"]) == g] for g in ("long_line", "letters")}
    lines = ["## Paired group (same sentence and font per index across conditions)", ""]
    lines += ["| Condition | N | Micro-CER | Micro-WER | Exact | Mean ms/image |", "| --- | ---: | ---: | ---: | ---: | ---: |"]
    for cond in ("clear", "tilt_2", "tilt_5", "dim", "grid", "blur"):
        rows = [r for r in paired if r["condition"] == cond]
        cer, wer, exact = _micro(rows)
        ms = sum(float(r["total_ms"]) for r in rows) / max(1, len(rows))
        lines.append(f"| {cond} | {len(rows)} | {cer:.2f}% | {wer:.2f}% | {exact:.1f}% | {ms:.0f} |")
    cer, wer, exact = _micro(paired)
    ms = sum(float(r["total_ms"]) for r in paired) / max(1, len(paired))
    lines.append(f"| all paired | {len(paired)} | {cer:.2f}% | {wer:.2f}% | {exact:.1f}% | {ms:.0f} |")

    lines += ["", "## Other groups (reported separately)", ""]
    lines += ["| Group | N | Micro-CER | Micro-WER | Exact | Mean ms/image |", "| --- | ---: | ---: | ---: | ---: | ---: |"]
    for name, rows in others.items():
        cer, wer, exact = _micro(rows)
        ms = sum(float(r["total_ms"]) for r in rows) / max(1, len(rows))
        lines.append(f"| {name} | {len(rows)} | {cer:.2f}% | {wer:.2f}% | {exact:.1f}% | {ms:.0f} |")

    lines += ["", "## Độ dài (ký tự sau chuẩn hóa): nhãn và dự đoán", ""]
    lines += [
        "| Điều kiện | N | Nhãn TB | Nhãn min-max | Dự đoán TB | Dự đoán min-max | Tỷ lệ TB (dự đoán / nhãn) | r (nhãn, dự đoán) |",
        "| --- | ---: | ---: | --- | ---: | --- | ---: | ---: |",
    ]
    for row in length_profile(paired + others["long_line"]):
        corr = "-" if row["corr_gt_pred"] is None else f"{row['corr_gt_pred']:.2f}"
        lines.append(
            f"| {row['condition']} | {row['n']} | {row['mean_gt']:.1f} | {row['min_gt']}-{row['max_gt']} "
            f"| {row['mean_pred']:.1f} | {row['min_pred']}-{row['max_pred']} | {row['mean_ratio']:.2f} | {corr} |"
        )
    one_line = sum(1 for r in records if int(r.get("line_count", 0)) == 1)
    lines += ["", f"- line_count = 1 for {one_line} of {len(records)} OK records (tổng số hộp đã phát hiện, từ results JSON)."]

    report = vietnamese_char_report(
        [(str(r["ground_truth"]), str(r["prediction"])) for r in paired], top_confusions=10_000
    )
    letters = [
        (ch, st) for ch, st in report["per_char"].items() if ch in VIETNAMESE_LETTERS and st.get("total", 0) > 0
    ]
    letters.sort(key=lambda kv: (kv[1]["recall"], -kv[1]["total"], kv[0]))
    lines += [
        "",
        "## Paired group: diacritics and 20 weakest letters",
        "",
        f"- tone_only_error_rate: {report['tone_only_error_rate'] * 100:.2f}%",
        f"- diacritic_error_rate: {report['diacritic_error_rate'] * 100:.2f}%",
        "",
        "| Letter | Recall | Correct / Total |",
        "| --- | ---: | ---: |",
    ]
    for ch, st in letters[:20]:
        lines.append(f"| `{ch}` | {st['recall'] * 100:.1f}% | {st['correct']} / {st['total']} |")

    lines += ["", "## Paired group: top deletions and substitutions (Vietnamese letters)", "", "| Ref | Hyp | Count |", "| --- | --- | ---: |"]
    confusions = [c for c in report.get("confusions", []) if c["ref"] in VIETNAMESE_LETTERS][:10]
    for c in confusions:
        hyp = c["hyp"] if c["hyp"] else "(deleted)"
        lines.append(f"| `{c['ref']}` | `{hyp}` | {c['count']} |")
    return "\n".join(lines) + "\n"


def greedy_decode(runner: OcrBenchmarkRunner, line_tensor: np.ndarray) -> tuple[list[int], str, int]:
    """Same greedy loop as OcrBenchmarkRunner._recognize_line, returning token ids too."""
    enc_name = runner.enc_session.get_inputs()[0].name
    dec_inputs = runner.dec_session.get_inputs()
    memory = runner.enc_session.run(None, {enc_name: line_tensor})[0]
    ids = [_SOS_ID]
    steps = 0
    vocab_size = len(runner.vocab)
    ended_by = "max_steps"
    for _ in range(runner.max_decode_steps):
        steps += 1
        tok = np.asarray(ids, dtype=np.int64).reshape(len(ids), 1)
        logits = runner.dec_session.run(None, {dec_inputs[0].name: tok, dec_inputs[1].name: memory})[0]
        best_id = int(np.argmax(logits.reshape(-1, vocab_size)[-1]))
        if best_id == _EOS_ID:
            ended_by = "eos"
            break
        ids.append(best_id)
    return ids, ended_by, steps


def trace_sample(runner: OcrBenchmarkRunner, image_path: str) -> dict:
    with Image.open(image_path) as im:
        page = preprocess_page(im)
    det_name = runner.det_session.get_inputs()[0].name
    prob_map = runner.det_session.run(None, {det_name: page["det_input"]})[0][0, 0]
    work_w, work_h = page["work_width"], page["work_height"]
    det_h, det_w = page["clean_dark"].shape
    boxes = extract_line_boxes(
        prob_map=prob_map,
        clean_dark=page["clean_dark"],
        work_w=work_w,
        work_h=work_h,
    )

    ys, xs = np.nonzero(page["clean_dark"] > _INK_THRESHOLD)
    scale_x = work_w / det_w
    ink_x = (
        [round(int(xs.min()) * scale_x), round((int(xs.max()) + 1) * scale_x)] if len(xs) else None
    )

    rows: list[dict] = []
    for idx, box in enumerate(boxes):
        tensor, target_w = prepare_line_tensor(page["work_rgb"], box)
        unclamped = 32.0 * box.clamp_to(work_w, work_h).width / max(1, box.clamp_to(work_w, work_h).height)
        ids, ended_by, steps = greedy_decode(runner, tensor)
        text_greedy = decode_token_ids([_SOS_ID] + ids, runner.vocab)
        text_runner, runner_steps, _, _ = runner._recognize_line(tensor)
        if text_greedy != text_runner or steps != runner_steps:
            raise RuntimeError("greedy copy diverged from OcrBenchmarkRunner._recognize_line")
        rows.append(
            {
                "box": idx,
                "left": box.left,
                "top": box.top,
                "right": box.right,
                "bottom": box.bottom,
                "width": box.width,
                "height": box.height,
                "target_w_unclamped": round(unclamped, 1),
                "target_w": target_w,
                "squeeze_factor": round(unclamped / target_w, 2) if target_w else 1.0,
                "decoded_tokens": len(ids),
                "decode_steps": steps,
                "ended_by": ended_by,
                "text": text_runner,
            }
        )
    return {
        "work_size": [work_w, work_h],
        "ink_x_range": ink_x,
        "box_count": len(boxes),
        "boxes": rows,
    }


def _md_escape(text: str) -> str:
    return text.replace("\n", " / ").replace("|", "\\|")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--results", required=True)
    parser.add_argument("--manifest", required=True)
    parser.add_argument("--condition", default="clear")
    parser.add_argument("--worst", type=int, default=10)
    parser.add_argument("--traced", type=int, default=3)
    parser.add_argument("--summary", action="store_true", help="print group summary tables and exit")
    parser.add_argument(
        "--deletion-split", action="store_true", help="print deleted-character counts split by all-caps ground truth"
    )
    args = parser.parse_args()

    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")

    if args.summary:
        print(summarize(args.results, args.manifest))
        return 0

    if args.deletion_split:
        with open(args.results, encoding="utf-8") as f:
            ok_records = [r for r in json.load(f)["records"] if r.get("status") == "ok"]
        split = deletion_split(ok_records)
        print(f"all-caps ground-truth records: {split['all_caps_records']}")
        print(f"other records: {split['other_records']}")
        print("deleted characters (all-caps records):", dict(split["deleted_all_caps"].most_common(10)))
        print("deleted characters (other records):", dict(split["deleted_other"].most_common(10)))
        return 0

    with open(args.results, encoding="utf-8") as f:
        records = [r for r in json.load(f)["records"] if r.get("status") == "ok"]
    selected = [r for r in records if r.get("condition") == args.condition]
    selected.sort(key=lambda r: float(r["raw_cer"]), reverse=True)
    selected = selected[: args.worst]

    print(f"## Worst {len(selected)} `{args.condition}` samples (by raw CER)\n")
    print("| ID | CER | Ground truth | Prediction | Classes |")
    print("| --- | ---: | --- | --- | --- |")
    for r in selected:
        classes = ", ".join(classify_errors(r["ground_truth"], r["prediction"]))
        print(
            f"| `{r['id']}` | {float(r['raw_cer']) * 100:.1f}% | {_md_escape(r['ground_truth'])} "
            f"| {_md_escape(r['prediction'])} | {classes} |"
        )

    manifest_dir = os.path.dirname(os.path.abspath(args.manifest))
    with open(args.manifest, encoding="utf-8") as f:
        manifest = {e["id"]: e for e in json.load(f)}
    runner = OcrBenchmarkRunner(enable_spelling=False, intra_op_threads=2)
    print(f"\n## Pipeline trace (max_decode_steps = {runner.max_decode_steps}, _TARGET_W_MAX = {_TARGET_W_MAX})\n")
    for r in selected[: args.traced]:
        image_path = os.path.normpath(os.path.join(manifest_dir, manifest[r["id"]]["image"]))
        trace = trace_sample(runner, image_path)
        gt_lines = len([ln for ln in r["ground_truth"].splitlines() if ln.strip()])
        print(f"### `{r['id']}` (CER {float(r['raw_cer']) * 100:.1f}%)")
        print(f"- Ground-truth lines: {gt_lines}; detector boxes: {trace['box_count']}")
        print(f"- Work size: {trace['work_size'][0]} x {trace['work_size'][1]}; ink x-range: {trace['ink_x_range']}")
        print("")
        print("| Box | left-right | top-bottom | W x H | targetW (unclamped) | targetW (clamped) | squeeze | tokens | steps | stop | text |")
        print("| ---: | --- | --- | --- | ---: | ---: | ---: | ---: | ---: | --- | --- |")
        for b in trace["boxes"]:
            print(
                f"| {b['box']} | {b['left']}-{b['right']} | {b['top']}-{b['bottom']} | {b['width']} x {b['height']} "
                f"| {b['target_w_unclamped']} | {b['target_w']} | {b['squeeze_factor']} | {b['decoded_tokens']} "
                f"| {b['decode_steps']} | {b['ended_by']} | {_md_escape(b['text'])} |"
            )
        print("")
        print(f"- Raw prediction (benchmark): {_md_escape(r['prediction'])}")
        print("")
    return 0


if __name__ == "__main__":
    sys.exit(main())
