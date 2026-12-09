import json
import os
import subprocess
import sys
import tempfile
import unittest

from diagnose_ocr_samples import classify_errors, deletion_split, length_profile

_SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "diagnose_ocr_samples.py")


def _rec(rid, cond, gt, pred, line_count=1):
    return {
        "id": rid,
        "condition": cond,
        "status": "ok",
        "ground_truth": gt,
        "prediction": pred,
        "raw_cer": 0.0,
        "raw_char_edits": 0,
        "ref_chars": len(gt),
        "raw_word_edits": 0,
        "ref_words": len(gt.split()),
        "exact_match": gt == pred,
        "total_ms": 1000.0,
        "line_count": line_count,
    }


class TestClassifyErrors(unittest.TestCase):
    def test_exact_match_is_labelled_exact(self):
        self.assertEqual(classify_errors("Trời mưa.", "Trời mưa."), ["exact"])

    def test_empty_prediction_is_deleted_line(self):
        self.assertEqual(classify_errors("Trời mưa to.", ""), ["deleted line"])

    def test_prefix_prediction_is_deleted_tail(self):
        labels = classify_errors("Hôm nay trời mưa nhỏ.", "Hôm nay trời")
        self.assertIn("deleted tail", labels)

    def test_missing_second_line_is_deleted_line(self):
        labels = classify_errors("Dòng một\nDòng hai", "Dòng một")
        self.assertIn("deleted line", labels)

    def test_tone_only_difference_is_missing_diacritics(self):
        labels = classify_errors("Trời mưa nhỏ", "Trời mưa nho")
        self.assertIn("missing diacritics", labels)

    def test_substitution_is_wrong_word(self):
        labels = classify_errors("cây cầu tre", "cây cầm tre")
        self.assertIn("wrong word", labels)

    def test_mid_text_deletion_is_not_left_unlabelled(self):
        labels = classify_errors("ngắm hoàng hôn.", "ngắm hoàn.")
        self.assertNotEqual(labels, ["other"])
        self.assertIn("wrong word", labels)

    def test_same_length_diacritic_swap_is_not_extra_text(self):
        self.assertEqual(classify_errors("Mặt bàn gỗ nhẵn bóng", "Mặt bàn gỗ nhắn bóng"), ["missing diacritics"])

    def test_extra_characters_are_extra_text(self):
        labels = classify_errors("Mèo nằm", "Mèo nằm ngủ ngon")
        self.assertIn("extra text", labels)


class TestDeletionSplit(unittest.TestCase):
    def test_deletions_are_split_by_all_caps_ground_truth(self):
        recs = [_rec("a", "letters", "ABCD", "AB"), _rec("b", "clear", "abcd", "ab")]
        split = deletion_split(recs)
        self.assertEqual(split["all_caps_records"], 1)
        self.assertEqual(split["other_records"], 1)
        self.assertEqual(sum(split["deleted_all_caps"].values()), 2)
        self.assertEqual(sum(split["deleted_other"].values()), 2)
        self.assertEqual(split["deleted_all_caps"]["C"], 1)
        self.assertEqual(split["deleted_other"]["c"], 1)


class TestLengthProfile(unittest.TestCase):
    def test_prediction_shorter_than_truth_has_ratio_below_one(self):
        rows = {r["condition"]: r for r in length_profile([_rec("a", "long_line", "x" * 100, "x" * 60),
                                                          _rec("b", "clear", "y" * 40, "y" * 40)])}
        self.assertEqual(rows["long_line"]["mean_gt"], 100)
        self.assertEqual(rows["long_line"]["mean_pred"], 60)
        self.assertLess(rows["long_line"]["mean_ratio"], 1.0)
        self.assertEqual(rows["clear"]["mean_ratio"], 1.0)


class TestSummaryCli(unittest.TestCase):
    def test_summary_runs_with_redirected_stdout_and_no_utf8_env(self):
        records = [
            _rec("p1", "clear", "Hôm nay trời mưa nhỏ.", "Hôm nay trời mưa nhỏ."),
            _rec("l1", "long_line", "Mẹ dặn con ăn đủ rau xanh. Cuối tuần đi chơi.", "Mẹ dặn con ăn"),
        ]
        manifest = [
            {"id": "p1", "group": "paired", "image": "p1.png", "condition": "clear",
             "ground_truth": records[0]["ground_truth"], "writer": "w"},
            {"id": "l1", "group": "long_line", "image": "l1.png", "condition": "long_line",
             "ground_truth": records[1]["ground_truth"], "writer": "w"},
        ]
        env = {k: v for k, v in os.environ.items() if k != "PYTHONIOENCODING"}
        with tempfile.TemporaryDirectory() as tmp:
            results_path = os.path.join(tmp, "results.json")
            manifest_path = os.path.join(tmp, "manifest.json")
            with open(results_path, "w", encoding="utf-8") as f:
                json.dump({"records": records}, f, ensure_ascii=False)
            with open(manifest_path, "w", encoding="utf-8") as f:
                json.dump(manifest, f, ensure_ascii=False)
            proc = subprocess.run(
                [sys.executable, _SCRIPT, "--results", results_path, "--manifest", manifest_path, "--summary"],
                capture_output=True,
                env=env,
            )
        self.assertEqual(proc.returncode, 0, proc.stderr.decode("utf-8", errors="replace"))
        out = proc.stdout.decode("utf-8")
        self.assertIn("Paired group", out)
        self.assertIn("Độ dài", out)
        self.assertIn("line_count = 1", out)


if __name__ == "__main__":
    unittest.main()
