"""CLI benchmark for DBNet + VietOCR ONNX accuracy (CER/WER) and latency."""

from __future__ import annotations

import argparse
import json
import os
import re
import statistics
import sys

from PIL import Image, ImageDraw, ImageFont

from ocr_benchmark_runner import OcrBenchmarkRunner
from ocr_metrics import (
    VIETNAMESE_LETTERS,
    compute_cer,
    compute_wer,
    normalize_vi_text,
    summarize_records,
    vietnamese_char_report,
)

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(TOOLS_DIR)
_VI_LETTER_SET = frozenset(VIETNAMESE_LETTERS)
_TAG_PATTERN = re.compile(r"[A-Za-z0-9_-]+")
_WEAKEST_LETTERS = 20
_TOP_CONFUSIONS_SHOWN = 10


def _configure_stdio() -> None:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")


def load_manifest(manifest_path: str) -> list[dict]:
    """Load JSON manifest (list or {'samples': [...]}) and resolve image paths."""
    abs_manifest = os.path.abspath(manifest_path)
    base_dir = os.path.dirname(abs_manifest)
    with open(abs_manifest, encoding="utf-8") as f:
        payload = json.load(f)

    items = payload["samples"] if isinstance(payload, dict) else payload
    if not isinstance(items, list):
        raise ValueError("Manifest must be a JSON list or {'samples': [...]}")

    normalized: list[dict] = []
    for idx, raw in enumerate(items):
        entry = dict(raw)
        img_rel = str(entry["image"])
        entry["image"] = (
            img_rel if os.path.isabs(img_rel) else os.path.normpath(os.path.join(base_dir, img_rel))
        )
        entry.setdefault("id", f"sample_{idx + 1:03d}")
        entry.setdefault("condition", "unspecified")
        entry.setdefault("ground_truth", "")
        normalized.append(entry)
    return normalized


def _load_vi_font(size: int = 34) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = [
        r"C:\Windows\Fonts\segoeui.ttf",
        r"C:\Windows\Fonts\arial.ttf",
        r"C:\Windows\Fonts\times.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    ]
    for path in candidates:
        if os.path.exists(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def generate_synthetic_dataset(out_dir: str) -> str:
    """Create 5 synthetic Vietnamese test images across lighting/grid/tilt conditions."""
    os.makedirs(out_dir, exist_ok=True)
    font = _load_vi_font(34)
    specs = [
        {
            "id": "syn_01_clear_1line",
            "condition": "clear",
            "lines": ["Hôm nay em đi học sớm."],
            "grid": False,
            "bg": (250, 250, 250),
            "ink": (20, 20, 25),
            "rotate": 0.0,
        },
        {
            "id": "syn_02_clear_2lines",
            "condition": "clear",
            "lines": [
                "Chiều nay trời nắng đẹp,",
                "chúng em cùng nhau ôn bài.",
            ],
            "grid": False,
            "bg": (248, 248, 246),
            "ink": (25, 25, 35),
            "rotate": 0.0,
        },
        {
            "id": "syn_03_grid_notebook",
            "condition": "grid",
            "lines": [
                "Tiếng Việt giàu thanh điệu,",
                "giữ gìn vở sạch chữ đẹp.",
            ],
            "grid": True,
            "bg": (246, 248, 252),
            "ink": (18, 30, 120),
            "rotate": 0.0,
        },
        {
            "id": "syn_04_dim_low_contrast",
            "condition": "dim",
            "lines": ["Bạn ấy viết chữ rất cẩn thận."],
            "grid": False,
            "bg": (185, 185, 182),
            "ink": (75, 75, 80),
            "rotate": 0.0,
        },
        {
            "id": "syn_05_tilted_3deg",
            "condition": "tilted",
            "lines": [
                "Kiểm tra chính tả tiếng Việt",
                "trên điện thoại Android.",
            ],
            "grid": True,
            "bg": (248, 248, 248),
            "ink": (20, 20, 20),
            "rotate": 3.0,
        },
    ]

    manifest_rows: list[dict] = []
    for spec in specs:
        w, h = 920, 260
        img = Image.new("RGB", (w, h), spec["bg"])
        draw = ImageDraw.Draw(img)
        if spec["grid"]:
            for gx in range(0, w, 36):
                draw.line([(gx, 0), (gx, h)], fill=(175, 185, 205), width=1)
            for gy in range(0, h, 36):
                draw.line([(0, gy), (w, gy)], fill=(175, 185, 205), width=1)

        y = 58 if len(spec["lines"]) == 2 else 98
        for line in spec["lines"]:
            draw.text((64, y), line, fill=spec["ink"], font=font)
            y += 78

        if spec["rotate"] != 0.0:
            img = img.rotate(
                spec["rotate"],
                resample=Image.Resampling.BICUBIC,
                expand=False,
                fillcolor=spec["bg"],
            )

        filename = f"{spec['id']}.png"
        img.save(os.path.join(out_dir, filename))
        manifest_rows.append(
            {
                "id": spec["id"],
                "image": filename,
                "ground_truth": "\n".join(spec["lines"]),
                "condition": spec["condition"],
                "writer": "synthetic",
            }
        )

    manifest_path = os.path.join(out_dir, "manifest.json")
    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(manifest_rows, f, ensure_ascii=False, indent=2)
    return manifest_path


def evaluate_manifest(
    manifest_path: str,
    runner: OcrBenchmarkRunner,
    *,
    runs: int = 1,
    with_spelling: bool = False,
    overlay_dir: str | None = None,
) -> tuple[dict, list[dict]]:
    """Run OCR benchmark across manifest samples, isolating per-sample failures."""
    samples = load_manifest(manifest_path)
    records: list[dict] = []
    reps = max(1, runs)

    for item in samples:
        sample_id = str(item["id"])
        condition = str(item.get("condition") or "unspecified")
        gt = str(item.get("ground_truth") or "")
        img_path = str(item["image"])
        overlay_path = (
            os.path.join(overlay_dir, f"{sample_id}.png")
            if overlay_dir is not None
            else None
        )

        try:
            rep_results = []
            for rep in range(reps):
                res = runner.run_image(
                    img_path,
                    with_spelling=with_spelling,
                    overlay_path=overlay_path if rep == 0 else None,
                )
                rep_results.append(res)

            first = rep_results[0]
            raw_cer, raw_c_edits, ref_chars = compute_cer(gt, first.raw_text)
            raw_wer, raw_w_edits, ref_words = compute_wer(gt, first.raw_text)
            exact_match = normalize_vi_text(gt) == normalize_vi_text(first.raw_text)

            rec: dict = {
                "id": sample_id,
                "image": img_path,
                "condition": condition,
                "status": "ok",
                "ground_truth": gt,
                "prediction": first.raw_text,
                "line_count": first.line_count,
                "gt_line_count": len([ln for ln in gt.splitlines() if ln.strip()]),
                "dec_steps": first.dec_steps,
                "raw_cer": raw_cer,
                "raw_wer": raw_wer,
                "raw_char_edits": raw_c_edits,
                "ref_chars": ref_chars,
                "raw_word_edits": raw_w_edits,
                "ref_words": ref_words,
                "exact_match": exact_match,
                "preprocess_ms": statistics.median(r.preprocess_ms for r in rep_results),
                "det_ms": statistics.median(r.det_ms for r in rep_results),
                "box_extract_ms": statistics.median(r.box_extract_ms for r in rep_results),
                "enc_ms": statistics.median(r.enc_ms for r in rep_results),
                "dec_ms": statistics.median(r.dec_ms for r in rep_results),
                "spell_ms": statistics.median(r.spell_ms for r in rep_results),
                "total_ms": statistics.median(r.total_ms for r in rep_results),
                "work_size": list(first.work_size),
                "det_size": list(first.det_size),
            }

            if with_spelling and first.post_spell_text is not None:
                sp_cer, sp_c_edits, _ = compute_cer(gt, first.post_spell_text)
                sp_wer, sp_w_edits, _ = compute_wer(gt, first.post_spell_text)
                rec["post_spell_prediction"] = first.post_spell_text
                rec["spell_cer"] = sp_cer
                rec["spell_wer"] = sp_wer
                rec["spell_char_edits"] = sp_c_edits
                rec["spell_word_edits"] = sp_w_edits

            if "mlkit_prediction" in item and item["mlkit_prediction"] is not None:
                ml_cer, ml_edits, _ = compute_cer(gt, str(item["mlkit_prediction"]))
                rec["mlkit_prediction"] = str(item["mlkit_prediction"])
                rec["mlkit_cer"] = ml_cer
                rec["mlkit_char_edits"] = ml_edits

            records.append(rec)
        except Exception as exc:  # noqa: BLE001
            records.append(
                {
                    "id": sample_id,
                    "image": img_path,
                    "condition": condition,
                    "status": "error",
                    "error": f"{type(exc).__name__}: {exc}",
                }
            )

    summary = summarize_records(records)
    return summary, records


def results_file_names(tag: str = "") -> tuple[str, str]:
    """Return (results JSON, report Markdown) file names, suffixed with ``_<tag>`` when given."""
    suffix = f"_{tag}" if tag else ""
    return f"results{suffix}.json", f"report{suffix}.md"


def build_char_report(records: list[dict]) -> dict:
    """Per-character report over OK records: overall (top-level keys) and ``by_condition``.

    Uses ground_truth / prediction (raw OCR, no spelling) from each OK record.
    """
    ok = [r for r in records if r.get("status") == "ok"]

    def _pairs(rows: list[dict]) -> list[tuple[str, str]]:
        return [(str(r.get("ground_truth", "")), str(r.get("prediction", ""))) for r in rows]

    report = vietnamese_char_report(_pairs(ok), top_confusions=10_000)
    by_condition: dict[str, dict] = {}
    groups: dict[str, list[dict]] = {}
    for rec in ok:
        groups.setdefault(str(rec.get("condition") or "unspecified"), []).append(rec)
    for cond, rows in sorted(groups.items()):
        by_condition[cond] = vietnamese_char_report(_pairs(rows), top_confusions=20)
    report["by_condition"] = by_condition
    return report


def build_results_payload(
    summary: dict,
    records: list[dict],
    *,
    char_report: dict,
    init_ms: dict[str, float],
    warmup_ms: float,
    tag: str = "",
    run_options: dict | None = None,
) -> dict:
    payload = {
        "tag": tag,
        "session_init_ms": init_ms,
        "warmup_ms": warmup_ms,
        "summary": summary,
        "char_report": char_report,
        "records": records,
    }
    if run_options is not None:
        payload["run_options"] = run_options
    return payload


def _render_char_section(char_report: dict) -> list[str]:
    per_char = char_report.get("per_char", {})
    letters = [
        (ch, st)
        for ch, st in per_char.items()
        if ch in _VI_LETTER_SET and st.get("total", 0) > 0
    ]
    # Weakest by recall; ties go to the letter with more evidence, then to the letter itself.
    letters.sort(key=lambda kv: (kv[1]["recall"], -kv[1]["total"], kv[0]))

    lines = [
        "",
        "## 7. Nhận diện theo ký tự",
        "",
        "Ghi chú: đối chiếu theo NFC, không chuẩn hóa vị trí dấu kiểu cũ/mới (khác với CER/WER ở trên). "
        "Bảng chỉ xét chữ cái tiếng Việt (`VIETNAMESE_LETTERS`).",
        "",
        f"- **Tone-only error rate:** {char_report.get('tone_only_error_rate', 0.0) * 100:.2f}%",
        f"- **Diacritic error rate:** {char_report.get('diacritic_error_rate', 0.0) * 100:.2f}%",
        "",
        f"### {_WEAKEST_LETTERS} chữ cái có recall thấp nhất",
        "",
        "| Ký tự | Recall | Đúng / Tổng |",
        "| --- | ---: | ---: |",
    ]
    for ch, st in letters[:_WEAKEST_LETTERS]:
        lines.append(f"| `{ch}` | {st['recall'] * 100:.1f}% | {st['correct']} / {st['total']} |")
    if not letters:
        lines.append("| - | - | - |")

    confusions = [
        c for c in char_report.get("confusions", []) if c["ref"] in _VI_LETTER_SET
    ][:_TOP_CONFUSIONS_SHOWN]
    lines.extend(
        [
            "",
            "### Top nhầm lẫn (ký tự tiếng Việt đúng → ký tự dự đoán)",
            "",
            "| Đúng | Dự đoán | Số lần |",
            "| --- | --- | ---: |",
        ]
    )
    if not confusions:
        lines.append("| - | - | 0 |")
    for c in confusions:
        hyp = c["hyp"] if c["hyp"] else "(xóa)"
        lines.append(f"| `{c['ref']}` | `{hyp}` | {c['count']} |")
    return lines


def render_markdown_report(
    summary: dict,
    records: list[dict],
    *,
    init_ms: dict[str, float],
    char_report: dict | None = None,
    tag: str = "",
) -> str:
    ov = summary["overall"]
    title = "# DBNet + VietOCR ONNX Benchmark Report"
    if tag:
        title += f" (tag: {tag})"
    lines = [
        title,
        "",
        "## 1. Session Initialization (Cold Start)",
        "",
        "| Model | Init (ms) |",
        "| --- | ---: |",
    ]
    for name, ms in init_ms.items():
        lines.append(f"| `{name}` | {ms:.2f} |")

    lines.extend(
        [
            "",
            "## 2. Overall Accuracy & Latency",
            "",
            f"- **Samples OK / Error:** {ov['ok_count']} / {ov['error_count']}",
            f"- **Micro-CER (OCR raw):** {ov['micro_cer'] * 100:.2f}%",
            f"- **Macro-CER (OCR raw):** {ov['macro_cer'] * 100:.2f}%",
            f"- **Micro-WER (OCR raw):** {ov['micro_wer'] * 100:.2f}%",
            f"- **Exact Match Rate:** {ov['exact_match_rate'] * 100:.1f}%",
            f"- **Latency (mean / median / p95):** {ov['latency_ms']['mean']:.1f} / {ov['latency_ms']['median']:.1f} / {ov['latency_ms']['p95']:.1f} ms",
            f"- **Throughput:** {ov['ms_per_line']:.1f} ms/line | {ov['ms_per_decode_step']:.2f} ms/decode_step",
        ]
    )

    if "post_spell_micro_cer" in ov:
        lines.append(
            f"- **Post-Spelling Micro-CER:** {ov['post_spell_micro_cer'] * 100:.2f}% (delta: {ov['cer_delta'] * 100:+.2f} pp)"
        )
    if "mlkit_micro_cer" in ov:
        lines.append(
            f"- **ML Kit Baseline Micro-CER:** {ov['mlkit_micro_cer'] * 100:.2f}%"
        )

    stages = ov.get("stages_mean_ms") or {}
    if stages:
        lines.extend(
            [
                "",
                "## 3. Mean Per-Stage Latency",
                "",
                "| Preprocess | DBNet Det | Box Extract | VietOCR Enc | VietOCR Dec | Spelling |",
                "| ---: | ---: | ---: | ---: | ---: | ---: |",
                f"| {stages.get('preprocess_ms', 0):.1f} ms | {stages.get('det_ms', 0):.1f} ms | "
                f"{stages.get('box_extract_ms', 0):.1f} ms | {stages.get('enc_ms', 0):.1f} ms | "
                f"{stages.get('dec_ms', 0):.1f} ms | {stages.get('spell_ms', 0):.1f} ms |",
            ]
        )

    lines.extend(
        [
            "",
            "## 4. Breakdown by Condition",
            "",
            "| Condition | OK | Err | Micro-CER | Micro-WER | Median (ms) | P95 (ms) |",
            "| --- | ---: | ---: | ---: | ---: | ---: | ---: |",
        ]
    )
    for cond, grp in summary["by_condition"].items():
        lines.append(
            f"| {cond} | {grp['ok_count']} | {grp['error_count']} | "
            f"{grp['micro_cer'] * 100:.2f}% | {grp['micro_wer'] * 100:.2f}% | "
            f"{grp['latency_ms']['median']:.1f} | {grp['latency_ms']['p95']:.1f} |"
        )

    ok_recs = sorted(
        (r for r in records if r.get("status") == "ok"),
        key=lambda r: float(r.get("raw_cer", 0.0)),
        reverse=True,
    )
    if ok_recs:
        lines.extend(
            [
                "",
                "## 5. Worst Samples (by Raw CER)",
                "",
                "| ID | Cond | CER | Ground Truth | OCR Prediction |",
                "| --- | --- | ---: | --- | --- |",
            ]
        )
        for r in ok_recs[:5]:
            gt_one = str(r.get("ground_truth", "")).replace("\n", " / ").replace("|", "\\|")
            pr_one = str(r.get("prediction", "")).replace("\n", " / ").replace("|", "\\|")
            lines.append(
                f"| `{r['id']}` | {r['condition']} | {r['raw_cer'] * 100:.2f}% | {gt_one} | {pr_one} |"
            )

    err_recs = [r for r in records if r.get("status") != "ok"]
    if err_recs:
        lines.extend(["", "## 6. Errored Samples", ""])
        for r in err_recs:
            lines.append(f"- `{r['id']}` ({r['condition']}): {r.get('error', 'unknown')}")

    if char_report is None:
        char_report = build_char_report(records)
    lines.extend(_render_char_section(char_report))

    return "\n".join(lines) + "\n"


def _beam_width_arg(value: str) -> int:
    try:
        width = int(value)
    except ValueError:
        raise argparse.ArgumentTypeError(f"không phải số nguyên: {value!r}")
    if width < 1:
        raise argparse.ArgumentTypeError(f"--beam-width phải >= 1, nhận {width}")
    return width


def main() -> None:
    _configure_stdio()
    parser = argparse.ArgumentParser(
        description="Benchmark DBNet + VietOCR ONNX accuracy and latency."
    )
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--manifest", help="Path to JSON dataset manifest.")
    group.add_argument(
        "--synthetic-smoke",
        action="store_true",
        help="Generate and evaluate a 5-sample synthetic Vietnamese smoke dataset.",
    )
    parser.add_argument(
        "--out-dir",
        default=os.path.join(REPO_ROOT, "build", "ocr_benchmark"),
        help="Directory to write results.json, report.md, and optional overlays.",
    )
    parser.add_argument("--warmup", type=int, default=1)
    parser.add_argument("--runs", type=int, default=1)
    parser.add_argument("--with-spelling", action="store_true")
    parser.add_argument("--save-overlays", action="store_true")
    parser.add_argument("--threads", type=int, default=2)
    parser.add_argument(
        "--max-line-aspect",
        type=int,
        default=0,
        help="Cắt dòng có width/height > giá trị này tại khoảng trống mực; 0 = tắt.",
    )
    parser.add_argument(
        "--deskew",
        action="store_true",
        help="Ước lượng góc nghiêng trang và xoay thẳng trước khi nhận dạng (chỉ khi |góc| >= 0.75).",
    )
    parser.add_argument(
        "--beam-width",
        type=_beam_width_arg,
        default=1,
        help="Độ rộng beam search; 1 = greedy (mặc định, giữ nguyên hành vi cũ).",
    )
    parser.add_argument(
        "--ban-special",
        action="store_true",
        help="Đối chứng: cấm pad/sos/mask khi giải mã greedy (beam > 1 luôn cấm).",
    )
    parser.add_argument(
        "--tag",
        default="",
        help="Nhãn ghi vào tên file báo cáo, ví dụ baseline -> results_baseline.json, report_baseline.md.",
    )
    args = parser.parse_args()
    if args.tag and not _TAG_PATTERN.fullmatch(args.tag):
        parser.error("--tag chỉ được gồm chữ cái ASCII, chữ số, '_' hoặc '-'")

    os.makedirs(args.out_dir, exist_ok=True)
    manifest_path = (
        generate_synthetic_dataset(os.path.join(args.out_dir, "synthetic_data"))
        if args.synthetic_smoke
        else args.manifest
    )

    runner = OcrBenchmarkRunner(
        enable_spelling=args.with_spelling,
        intra_op_threads=args.threads,
        max_line_aspect=args.max_line_aspect,
        deskew=args.deskew,
        beam_width=args.beam_width,
        ban_special=args.ban_special,
    )
    warmup_ms = runner.warmup(runs=args.warmup)

    overlay_dir = os.path.join(args.out_dir, "overlays") if args.save_overlays else None
    summary, records = evaluate_manifest(
        manifest_path,
        runner,
        runs=args.runs,
        with_spelling=args.with_spelling,
        overlay_dir=overlay_dir,
    )

    char_report = build_char_report(records)
    payload = build_results_payload(
        summary,
        records,
        char_report=char_report,
        init_ms=runner.session_init_ms,
        warmup_ms=warmup_ms,
        tag=args.tag,
        run_options={"beam_width": args.beam_width, "ban_special": args.ban_special, "max_line_aspect": args.max_line_aspect, "deskew": args.deskew},
    )
    results_name, report_name = results_file_names(args.tag)
    with open(os.path.join(args.out_dir, results_name), "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False, indent=2)

    report_md = render_markdown_report(
        summary,
        records,
        init_ms=runner.session_init_ms,
        char_report=char_report,
        tag=args.tag,
    )
    with open(os.path.join(args.out_dir, report_name), "w", encoding="utf-8") as f:
        f.write(report_md)

    print(report_md)


if __name__ == "__main__":
    main()
