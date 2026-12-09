import contextlib
import io
import json
import os
import sys
import tempfile
import unittest
from types import SimpleNamespace
from unittest import mock

import benchmark_ocr
from benchmark_ocr import (
    build_char_report,
    build_results_payload,
    evaluate_manifest,
    generate_synthetic_dataset,
    load_manifest,
    main,
    render_markdown_report,
    results_file_names,
)
from ocr_metrics import VIETNAMESE_LETTERS, compute_cer, compute_wer, summarize_records


def _char_report(per_char, confusions=()):
    return {
        "per_char": per_char,
        "tone_only_error_rate": 0.0,
        "diacritic_error_rate": 0.0,
        "confusions": list(confusions),
        "by_condition": {},
    }


def _stat(recall, total=5):
    return {"total": total, "correct": round(recall * total), "recall": recall}


def _section_7(md):
    return md[md.index("## 7. Nhận diện theo ký tự"):]


def _weakest_rows(md):
    section = _section_7(md)
    start = section.index("### 20 chữ cái")
    end = section.index("### Top nhầm lẫn")
    return [ln for ln in section[start:end].splitlines() if ln.startswith("| `")]


def _ok_record(rec_id, condition, ground_truth, prediction):
    raw_cer, c_edits, c_ref = compute_cer(ground_truth, prediction)
    raw_wer, w_edits, w_ref = compute_wer(ground_truth, prediction)
    return {
        "id": rec_id,
        "image": f"{rec_id}.png",
        "condition": condition,
        "status": "ok",
        "ground_truth": ground_truth,
        "prediction": prediction,
        "line_count": 1,
        "gt_line_count": 1,
        "dec_steps": 10,
        "raw_cer": raw_cer,
        "raw_wer": raw_wer,
        "raw_char_edits": c_edits,
        "ref_chars": c_ref,
        "raw_word_edits": w_edits,
        "ref_words": w_ref,
        "exact_match": ground_truth == prediction,
        "preprocess_ms": 5.0,
        "det_ms": 40.0,
        "box_extract_ms": 2.0,
        "enc_ms": 60.0,
        "dec_ms": 90.0,
        "spell_ms": 0.0,
        "total_ms": 197.0,
    }


class _StubRunner:
    session_init_ms = {"det": 10.0, "enc": 20.0, "dec": 15.0}

    def warmup(self, runs=1):
        return 1.0

    def run_image(self, image_path, *, with_spelling=False, overlay_path=None):
        if not os.path.exists(image_path):
            raise FileNotFoundError(image_path)
        return SimpleNamespace(
            raw_text="hôm nay tôi đi học",
            post_spell_text="hôm nay tôi đi học" if with_spelling else None,
            line_texts=["hôm nay tôi đi học"],
            boxes=[],
            preprocess_ms=5.0,
            det_ms=40.0,
            box_extract_ms=2.0,
            enc_ms=60.0,
            dec_ms=90.0,
            spell_ms=10.0 if with_spelling else 0.0,
            total_ms=197.0,
            line_count=1,
            dec_steps=18,
            work_size=(640, 256),
            det_size=(640, 256),
        )


class TestBenchmarkOcrCli(unittest.TestCase):
    def test_missing_image_is_isolated_without_aborting_batch(self):
        # Review Focus #4
        with tempfile.TemporaryDirectory() as tmp:
            ok_img = os.path.join(tmp, "ok.png")
            with open(ok_img, "wb") as f:
                f.write(b"dummy")
            manifest = os.path.join(tmp, "manifest.json")
            with open(manifest, "w", encoding="utf-8") as f:
                json.dump(
                    [
                        {
                            "id": "ok1",
                            "image": "ok.png",
                            "ground_truth": "hôm nay tôi đi học",
                            "condition": "clear",
                        },
                        {
                            "id": "bad1",
                            "image": "does_not_exist.png",
                            "ground_truth": "abc",
                            "condition": "dim",
                        },
                    ],
                    f,
                    ensure_ascii=False,
                )

            summary, records = evaluate_manifest(
                manifest, _StubRunner(), with_spelling=True
            )
            self.assertEqual(summary["overall"]["ok_count"], 1)
            self.assertEqual(summary["overall"]["error_count"], 1)
            self.assertEqual(records[0]["status"], "ok")
            self.assertEqual(records[1]["status"], "error")
            md = render_markdown_report(
                summary, records, init_ms=_StubRunner.session_init_ms
            )
            self.assertIn("clear", md)
            self.assertIn("bad1", md)

    def test_synthetic_dataset_creates_five_conditions(self):
        with tempfile.TemporaryDirectory() as tmp:
            manifest_path = generate_synthetic_dataset(tmp)
            items = load_manifest(manifest_path)
            self.assertEqual(len(items), 5)
            for item in items:
                self.assertTrue(os.path.exists(item["image"]))

    def test_report_includes_char_report(self):
        records = [
            _ok_record("f1", "clear", "hòa bình, thỏa thuận", "hoà bình, thoả thuận"),
            _ok_record("f2", "dim", "ăn cơm ở đây", "an cơm ở đây"),
        ]
        summary = summarize_records(records)
        char_report = build_char_report(records)
        payload = build_results_payload(
            summary,
            records,
            char_report=char_report,
            init_ms=_StubRunner.session_init_ms,
            warmup_ms=1.0,
            tag="baseline",
        )
        self.assertIn("per_char", payload["char_report"])
        self.assertIn("dim", payload["char_report"]["by_condition"])
        self.assertIn("per_char", payload["char_report"]["by_condition"]["dim"])

        md = render_markdown_report(
            summary,
            records,
            init_ms=_StubRunner.session_init_ms,
            char_report=char_report,
        )
        self.assertIn("Nhận diện theo ký tự", md)
        self.assertIn("Top nhầm lẫn", md)

    def test_results_file_names_use_tag(self):
        self.assertEqual(results_file_names(""), ("results.json", "report.md"))
        self.assertEqual(
            results_file_names("baseline"),
            ("results_baseline.json", "report_baseline.md"),
        )

    def test_weakest_table_excludes_non_vietnamese_characters(self):
        per_char = {
            ".": _stat(0.0),
            "5": _stat(0.0),
            " ": _stat(0.0),
            "a": _stat(0.5),
        }
        confusions = [
            {"ref": ".", "hyp": "", "count": 9},
            {"ref": "5", "hyp": "6", "count": 4},
        ]
        md = render_markdown_report(
            summarize_records([]),
            [],
            init_ms={},
            char_report=_char_report(per_char, confusions),
        )
        rows = _weakest_rows(md)
        self.assertEqual(len(rows), 1)
        self.assertIn("`a`", rows[0])
        self.assertNotIn("| `.` |", _section_7(md))
        self.assertNotIn("| `5` |", _section_7(md))

    def test_weakest_table_has_twenty_rows_when_more_letters_have_errors(self):
        letters = list(dict.fromkeys(VIETNAMESE_LETTERS))[:25]
        per_char = {ch: _stat(0.0) for ch in letters}
        md = render_markdown_report(
            summarize_records([]),
            [],
            init_ms={},
            char_report=_char_report(per_char),
        )
        self.assertEqual(len(_weakest_rows(md)), 20)

    def test_weakest_table_shows_fewer_rows_when_fewer_letters_have_errors(self):
        letters = list(dict.fromkeys(VIETNAMESE_LETTERS))[:3]
        per_char = {ch: _stat(0.0) for ch in letters}
        md = render_markdown_report(
            summarize_records([]),
            [],
            init_ms={},
            char_report=_char_report(per_char),
        )
        self.assertEqual(len(_weakest_rows(md)), 3)

    def test_section_7_has_nfc_note_and_empty_fallback_row(self):
        md = render_markdown_report(
            summarize_records([]),
            [],
            init_ms={},
            char_report=_char_report({}),
        )
        section = _section_7(md)
        self.assertIn("NFC", section)
        self.assertIn("vị trí dấu", section)
        self.assertIn("kiểu cũ/mới", section)
        self.assertIn("CER/WER", section)
        self.assertIn("| - | - | - |", section)

    def test_empty_records_render_section_7_fallback(self):
        md = render_markdown_report(summarize_records([]), [], init_ms={})
        section = _section_7(md)
        self.assertIn("NFC", section)
        self.assertIn("vị trí dấu", section)
        self.assertIn("| - | - | - |", section)
        self.assertEqual(_weakest_rows(md), [])

    def _write_min_manifest(self, tmp):
        img = os.path.join(tmp, "ok.png")
        with open(img, "wb") as f:
            f.write(b"dummy")
        manifest = os.path.join(tmp, "manifest.json")
        with open(manifest, "w", encoding="utf-8") as f:
            json.dump(
                [
                    {
                        "id": "ok1",
                        "image": "ok.png",
                        "ground_truth": "hôm nay tôi đi học",
                        "condition": "clear",
                    }
                ],
                f,
                ensure_ascii=False,
            )
        return manifest

    def _run_main(self, argv_tail, out_dir, manifest):
        argv = ["benchmark_ocr.py", "--manifest", manifest, "--out-dir", out_dir,
                "--warmup", "0", "--runs", "1", *argv_tail]
        with mock.patch.object(benchmark_ocr, "OcrBenchmarkRunner",
                               lambda **kwargs: _StubRunner()), \
                mock.patch.object(sys, "argv", argv), \
                contextlib.redirect_stdout(io.StringIO()):
            main()

    def test_main_writes_tagged_file_names(self):
        with tempfile.TemporaryDirectory() as tmp:
            manifest = self._write_min_manifest(tmp)
            out_dir = os.path.join(tmp, "out")
            self._run_main(["--tag", "foo"], out_dir, manifest)
            self.assertTrue(os.path.exists(os.path.join(out_dir, "results_foo.json")))
            self.assertTrue(os.path.exists(os.path.join(out_dir, "report_foo.md")))
            self.assertFalse(os.path.exists(os.path.join(out_dir, "results.json")))
            self.assertFalse(os.path.exists(os.path.join(out_dir, "report.md")))
            with open(os.path.join(out_dir, "results_foo.json"), encoding="utf-8") as f:
                payload = json.load(f)
            self.assertEqual(payload["tag"], "foo")
            self.assertIn("per_char", payload["char_report"])

    def test_main_without_tag_writes_default_file_names(self):
        with tempfile.TemporaryDirectory() as tmp:
            manifest = self._write_min_manifest(tmp)
            out_dir = os.path.join(tmp, "out")
            self._run_main([], out_dir, manifest)
            self.assertTrue(os.path.exists(os.path.join(out_dir, "results.json")))
            self.assertTrue(os.path.exists(os.path.join(out_dir, "report.md")))
            self.assertFalse(os.path.exists(os.path.join(out_dir, "results_foo.json")))

    def test_beam_width_below_one_is_rejected_before_any_run(self):
        with tempfile.TemporaryDirectory() as tmp:
            manifest = self._write_min_manifest(tmp)
            out_dir = os.path.join(tmp, "out")
            err = io.StringIO()
            with contextlib.redirect_stderr(err), self.assertRaises(SystemExit) as ctx:
                self._run_main(["--beam-width", "0"], out_dir, manifest)
            self.assertEqual(ctx.exception.code, 2)
            self.assertIn("--beam-width phải >= 1", err.getvalue())
            self.assertFalse(os.path.exists(out_dir))


if __name__ == "__main__":
    unittest.main()
