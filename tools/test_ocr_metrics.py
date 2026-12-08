import unittest

from ocr_metrics import (
    compute_cer,
    compute_wer,
    edit_distance,
    normalize_vi_text,
    summarize_records,
)


class TestOcrMetrics(unittest.TestCase):
    def test_nfd_and_old_tone_normalize_to_zero_cer(self):
        # Review Focus #1: NFD combining marks and old/new Vietnamese tone placement
        ref = "Hòa bình tiếng Việt"
        hyp_nfd = "Ho\u0061\u0300 bi\u0300nh tie\u0302\u0301ng Vie\u0323\u0302t"
        cer, edits, ref_len = compute_cer(ref, hyp_nfd)
        self.assertEqual(edits, 0)
        self.assertEqual(cer, 0.0)
        self.assertEqual(ref_len, len(normalize_vi_text(ref)))

    def test_empty_inputs_never_divide_by_zero(self):
        # Review Focus #2
        self.assertEqual(compute_cer("", ""), (0.0, 0, 0))
        self.assertEqual(compute_cer("", "abc"), (1.0, 3, 0))
        self.assertEqual(compute_cer("abc", ""), (1.0, 3, 3))
        self.assertEqual(compute_wer("", ""), (0.0, 0, 0))
        self.assertEqual(compute_wer("", "một"), (1.0, 1, 0))

    def test_cer_and_wer_values(self):
        # "học xinh" vs "học sinh": 1 char edit out of 8, 1 word edit out of 2
        cer, c_edits, c_len = compute_cer("học sinh", "học xinh")
        wer, w_edits, w_len = compute_wer("học sinh", "học xinh")
        self.assertEqual((c_edits, c_len), (1, 8))
        self.assertAlmostEqual(cer, 1 / 8, places=6)
        self.assertEqual((w_edits, w_len), (1, 2))
        self.assertAlmostEqual(wer, 0.5, places=6)
        self.assertEqual(edit_distance(list("abc"), list("axc")), 1)

    def test_summarize_records_groups_by_condition_and_skips_errors(self):
        records = [
            {
                "id": "1",
                "status": "ok",
                "condition": "clear",
                "raw_char_edits": 1,
                "ref_chars": 10,
                "raw_word_edits": 1,
                "ref_words": 2,
                "raw_cer": 0.1,
                "raw_wer": 0.5,
                "exact_match": False,
                "total_ms": 100.0,
                "line_count": 2,
                "dec_steps": 10,
            },
            {
                "id": "2",
                "status": "ok",
                "condition": "grid",
                "raw_char_edits": 0,
                "ref_chars": 10,
                "raw_word_edits": 0,
                "ref_words": 2,
                "raw_cer": 0.0,
                "raw_wer": 0.0,
                "exact_match": True,
                "total_ms": 200.0,
                "line_count": 1,
                "dec_steps": 10,
            },
            {"id": "3", "status": "error", "condition": "grid", "error": "missing"},
        ]
        summary = summarize_records(records)
        self.assertEqual(summary["overall"]["ok_count"], 2)
        self.assertEqual(summary["overall"]["error_count"], 1)
        self.assertAlmostEqual(summary["overall"]["micro_cer"], 1 / 20, places=6)
        self.assertAlmostEqual(summary["overall"]["exact_match_rate"], 0.5, places=6)
        self.assertAlmostEqual(summary["overall"]["latency_ms"]["mean"], 150.0, places=6)
        self.assertAlmostEqual(summary["by_condition"]["grid"]["micro_cer"], 0.0, places=6)


if __name__ == "__main__":
    unittest.main()
