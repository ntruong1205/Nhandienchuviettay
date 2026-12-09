import json
import os
import random
import re
import tempfile
import unittest
from pathlib import Path

from PIL import Image, ImageStat

from ocr_metrics import VIETNAMESE_LETTERS
import make_vi_coverage_set as mvc

WINDOWS_FONT_DIR = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts"
_VI_FONT_CANDIDATES = ("arial.ttf", "calibri.ttf", "Inkfree.ttf", "segoepr.ttf", "LHANDW.TTF")
_NON_VI_FONT_CANDIDATES = ("WINGDNG2.TTF", "WINGDNG3.TTF", "MTEXTRA.TTF", "SegoeIcons.ttf")


def _first_existing(names):
    for name in names:
        path = WINDOWS_FONT_DIR / name
        if path.exists():
            return str(path)
    return None


def _vi_font():
    for name in _VI_FONT_CANDIDATES:
        path = WINDOWS_FONT_DIR / name
        if path.exists() and not (set(VIETNAMESE_LETTERS) - mvc.font_supported_chars(str(path))):
            return str(path)
    return None


def _estimate_tilt_degrees(image: Image.Image) -> float:
    """Estimate the signed tilt of a single text line by projection-profile maximisation."""
    mask = image.convert("L").point(lambda v: 255 if v < 128 else 0)
    height = mask.height

    def score(angle: float) -> float:
        rotated = mask.rotate(angle, resample=Image.Resampling.NEAREST, fillcolor=0)
        rows = list(rotated.resize((1, height), Image.Resampling.BOX).getdata())
        mean = sum(rows) / len(rows)
        return sum((r - mean) ** 2 for r in rows)

    best = max((x / 2 for x in range(-16, 17)), key=score)
    fine = max((best + x / 10 for x in range(-5, 6)), key=score)
    # rotate(a) is applied to the tilted image; deskewing rotates by -tilt, so tilt = -a.
    return -fine


class TestCoverageSentences(unittest.TestCase):
    def test_every_letter_appears_at_least_three_times(self):
        text = "".join(mvc.build_coverage_sentences())
        missing = [ch for ch in VIETNAMESE_LETTERS if text.count(ch) < 3]
        self.assertFalse(missing, f"letters under 3 occurrences: {''.join(missing)}")

    def test_sentences_are_deterministic(self):
        self.assertEqual(mvc.build_coverage_sentences(), mvc.build_coverage_sentences())

    def test_has_at_least_ten_long_sentences(self):
        long_sentences = [s for s in mvc.build_coverage_sentences() if len(s) >= 60]
        self.assertGreaterEqual(len(long_sentences), 10)

    def test_has_at_least_eight_sentences(self):
        self.assertGreaterEqual(len(mvc.build_coverage_sentences()), 8)


class TestRendering(unittest.TestCase):
    def test_render_tilt_rotates_by_requested_angle(self):
        font = _vi_font() or _first_existing(("arial.ttf", "calibri.ttf"))
        if font is None:
            self.skipTest("no usable system font in C:\\Windows\\Fonts")
        text = mvc.build_coverage_sentences()[0]
        for condition, degrees in (("tilt_5", 5), ("tilt_2", 2)):
            with self.subTest(condition=condition):
                image, tilt = mvc.render_sample_info(text, font, condition, random.Random(7))
                self.assertIn(tilt, (-degrees, degrees))
                estimated = _estimate_tilt_degrees(image)
                self.assertLessEqual(abs(estimated - tilt), 1.0, f"estimated {estimated}, expected {tilt}")

    def test_tilt_fill_is_white(self):
        font = _vi_font() or _first_existing(("arial.ttf", "calibri.ttf"))
        if font is None:
            self.skipTest("no usable system font in C:\\Windows\\Fonts")
        image = mvc.render_sample(mvc.build_coverage_sentences()[0], font, "tilt_5", random.Random(7))
        corner = image.convert("RGB").getpixel((0, 0))
        self.assertEqual(corner, (255, 255, 255))

    def test_render_is_seeded(self):
        font = _vi_font() or _first_existing(("arial.ttf", "calibri.ttf"))
        if font is None:
            self.skipTest("no usable system font in C:\\Windows\\Fonts")
        text = mvc.build_coverage_sentences()[1]
        for condition in mvc.RENDER_CONDITIONS:
            with self.subTest(condition=condition):
                line = " ".join(mvc.build_coverage_sentences()[:2]) if condition == "long_line" else text
                first = mvc.render_sample(line, font, condition, random.Random(7))
                second = mvc.render_sample(line, font, condition, random.Random(7))
                self.assertEqual(first.size, second.size)
                self.assertEqual(first.tobytes(), second.tobytes())

    def test_long_line_joins_sentences_and_requires_90_chars(self):
        font = _vi_font() or _first_existing(("arial.ttf", "calibri.ttf"))
        if font is None:
            self.skipTest("no usable system font in C:\\Windows\\Fonts")
        sentences = mvc.build_coverage_sentences()
        joined = f"{sentences[0]} {sentences[1]}"
        self.assertGreaterEqual(len(joined), 90)
        image = mvc.render_sample(joined, font, "long_line", random.Random(7))
        self.assertGreater(image.width, image.height * 4)
        with self.assertRaises(ValueError):
            mvc.render_sample("Ngắn quá.", font, "long_line", random.Random(7))

    def test_unknown_condition_is_rejected(self):
        font = _vi_font() or _first_existing(("arial.ttf", "calibri.ttf"))
        if font is None:
            self.skipTest("no usable system font in C:\\Windows\\Fonts")
        with self.assertRaises(ValueError):
            mvc.render_sample("Xin chào.", font, "sepia", random.Random(7))


class TestFontCoverage(unittest.TestCase):
    def test_font_without_vietnamese_glyphs_is_rejected(self):
        font = _first_existing(_NON_VI_FONT_CANDIDATES)
        if font is None:
            self.skipTest("no non-Vietnamese symbol font in C:\\Windows\\Fonts")
        qualifying, skipped = mvc.split_fonts_by_coverage([font])
        self.assertEqual(qualifying, [])
        self.assertEqual(len(skipped), 1)
        self.assertEqual(skipped[0][0], font)
        self.assertGreater(skipped[0][1], 0)

    def test_vietnamese_font_is_accepted(self):
        font = _vi_font()
        if font is None:
            self.skipTest("no Vietnamese-capable system font in C:\\Windows\\Fonts")
        qualifying, skipped = mvc.split_fonts_by_coverage([font])
        self.assertEqual(qualifying, [font])
        self.assertEqual(skipped, [])


class TestDatasetOutputs(unittest.TestCase):
    def test_build_dataset_writes_manifest_with_schema(self):
        font = _vi_font()
        if font is None:
            self.skipTest("no Vietnamese-capable system font in C:\\Windows\\Fonts")
        with tempfile.TemporaryDirectory() as tmp:
            out_dir = Path(tmp)
            mvc.build_dataset(out_dir, [font], seed=7)
            entries = json.loads((out_dir / "manifest.json").read_text(encoding="utf-8"))

            conditions = {e["condition"] for e in entries}
            self.assertGreaterEqual(len(conditions), 7)
            for condition in conditions:
                count = sum(1 for e in entries if e["condition"] == condition)
                self.assertGreaterEqual(count, 8, condition)

            for entry in entries:
                for key in ("id", "image", "ground_truth", "condition", "writer"):
                    self.assertIn(key, entry)
                self.assertTrue((out_dir / entry["image"]).is_file())
                self.assertEqual(entry["writer"], Path(font).stem)
                if entry["condition"].startswith("tilt_"):
                    self.assertIn(abs(entry["tilt_degrees"]), (2, 5))
                else:
                    self.assertNotIn("tilt_degrees", entry)

    def test_sheet_lists_every_sentence_and_has_manifest_sample(self):
        sheet = mvc.render_sheet()
        sentences = mvc.build_coverage_sentences()
        for sentence in sentences:
            self.assertIn(sentence, sheet)
        match = re.search(r"```json\n(.*?)\n```", sheet, re.S)
        self.assertIsNotNone(match, "sheet must contain a JSON manifest sample block")
        sample = json.loads(match.group(1))
        self.assertTrue(sample)
        self.assertTrue(all("ground_truth" in e for e in sample))

    def test_sheet_mentions_every_capture_condition(self):
        sheet = mvc.render_sheet()
        for label in ("thẳng", "nghiêng", "thiếu sáng", "vở ô ly", "dòng dài"):
            self.assertIn(label, sheet)


def _two_vi_fonts():
    candidates = [str(WINDOWS_FONT_DIR / n) for n in ("arial.ttf", "calibri.ttf", "times.ttf", "verdana.ttf")]
    candidates = [p for p in candidates if Path(p).exists()]
    qualifying, _ = mvc.split_fonts_by_coverage(candidates)
    return qualifying[:2] if len(qualifying) >= 2 else None


class TestPairedSentences(unittest.TestCase):
    def test_paired_sentences_are_24_distinct_sentences_of_at_most_60_chars(self):
        self.assertEqual(len(mvc.PAIRED_SENTENCES), 24)
        self.assertEqual(len(set(mvc.PAIRED_SENTENCES)), 24)
        for sentence in mvc.PAIRED_SENTENCES:
            self.assertLessEqual(len(sentence), 60, sentence)
            self.assertNotIn("\n", sentence)

    def test_long_line_text_reaches_90_chars_at_exact_boundary(self):
        # Two parts join to 89 characters; the third part must be added to reach 90.
        text = mvc._long_line_text(["a" * 44, "b" * 44, "c" * 10], 0)
        self.assertGreaterEqual(len(text), mvc.LONG_LINE_MIN_CHARS)
        self.assertEqual(text.count(" "), 2)

    def test_letter_rows_and_paired_sentences_cover_every_letter_three_times(self):
        rows = mvc.build_letter_rows()
        text = "".join(mvc.PAIRED_SENTENCES) + "".join(rows)
        missing = [ch for ch in VIETNAMESE_LETTERS if text.count(ch) < 3]
        self.assertFalse(missing, f"letters under 3 occurrences: {''.join(missing)}")


class TestPairedDataset(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        fonts = _two_vi_fonts()
        if fonts is None:
            raise unittest.SkipTest("need two Vietnamese-capable system fonts in C:\\Windows\\Fonts")
        cls._tmp = tempfile.TemporaryDirectory()
        cls.fonts = fonts
        cls.entries = mvc.build_dataset(Path(cls._tmp.name), fonts, seed=7)

    @classmethod
    def tearDownClass(cls):
        cls._tmp.cleanup()

    def test_paired_conditions_share_sentences_and_fonts(self):
        paired = [e for e in self.entries if e["group"] == "paired"]
        conditions = {"clear", "tilt_2", "tilt_5", "dim", "grid", "blur"}
        self.assertEqual({e["condition"] for e in paired}, conditions)
        truths = {c: sorted(e["ground_truth"] for e in paired if e["condition"] == c) for c in conditions}
        reference = truths["clear"]
        for condition in conditions:
            self.assertEqual(truths[condition], reference, condition)

        writers_by_sid: dict[int, set[str]] = {}
        truths_by_sid: dict[int, set[str]] = {}
        for e in paired:
            writers_by_sid.setdefault(e["sentence_id"], set()).add(e["writer"])
            truths_by_sid.setdefault(e["sentence_id"], set()).add(e["ground_truth"])
        self.assertEqual(len(writers_by_sid), 24)
        for sid in writers_by_sid:
            self.assertEqual(len(writers_by_sid[sid]), 1, f"sentence {sid} changes font across conditions")
            self.assertEqual(len(truths_by_sid[sid]), 1, f"sentence {sid} changes text across conditions")
        self.assertGreaterEqual(len({next(iter(w)) for w in writers_by_sid.values()}), 2)

    def test_long_line_group_joins_two_or_three_paired_sentences(self):
        long_entries = [e for e in self.entries if e["group"] == "long_line"]
        self.assertEqual(len(long_entries), mvc.LONG_LINE_COUNT)
        sentences = list(mvc.PAIRED_SENTENCES)
        for e in long_entries:
            self.assertEqual(e["condition"], "long_line")
            self.assertGreaterEqual(len(e["ground_truth"]), mvc.LONG_LINE_MIN_CHARS)
            matched = False
            for start in range(len(sentences)):
                for n in (2, 3):
                    chunk = [sentences[(start + k) % len(sentences)] for k in range(n)]
                    if e["ground_truth"] == " ".join(chunk):
                        matched = True
            self.assertTrue(matched, e["ground_truth"])

    def test_letters_group_is_separate_and_renders_letter_rows(self):
        letters = [e for e in self.entries if e["group"] == "letters"]
        self.assertTrue(letters)
        self.assertEqual({e["condition"] for e in letters}, {"letters"})
        self.assertEqual(sorted(e["ground_truth"] for e in letters), sorted(mvc.build_letter_rows()))
        for e in self.entries:
            self.assertIn(e["group"], {"paired", "long_line", "letters"})
            self.assertNotEqual(e["condition"], "tilt_3")
            if e["group"] == "paired":
                self.assertIsInstance(e["sentence_id"], int)


if __name__ == "__main__":
    unittest.main()
