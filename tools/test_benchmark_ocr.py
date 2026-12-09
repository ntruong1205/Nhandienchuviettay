import json
import os
import tempfile
import unittest
from types import SimpleNamespace

from benchmark_ocr import (
    build_char_report,
    build_results_payload,
    evaluate_manifest,
    generate_synthetic_dataset,
    load_manifest,
    render_markdown_report,
    results_file_names,
)
from ocr_metrics import compute_cer, compute_wer, summarize_records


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


if __name__ == "__main__":
    unittest.main()
