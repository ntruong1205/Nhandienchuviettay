import unittest

from diagnose_ocr_samples import classify_errors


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

    def test_extra_characters_are_extra_text(self):
        labels = classify_errors("Mèo nằm", "Mèo nằm ngủ ngon")
        self.assertIn("extra text", labels)


if __name__ == "__main__":
    unittest.main()
