import unittest
from pathlib import Path

from ocr_metrics import VIETNAMESE_LETTERS

VOCAB_PATH = Path(__file__).resolve().parents[1] / "assets" / "models" / "ocr" / "vietocr_vocab.txt"


class TestVocabCoverage(unittest.TestCase):
    def test_every_vietnamese_letter_is_in_ocr_vocab(self):
        text = VOCAB_PATH.read_text(encoding="utf-8").replace("\r\n", "\n")
        vocab_tokens = set(text.split("\n"))
        missing = [ch for ch in VIETNAMESE_LETTERS if ch not in vocab_tokens]
        self.assertFalse(
            missing,
            f"{len(missing)} Vietnamese letters missing from {VOCAB_PATH.name}: {''.join(missing)}",
        )


if __name__ == "__main__":
    unittest.main()
