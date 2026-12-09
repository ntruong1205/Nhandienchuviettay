import hashlib
import os
import tempfile
import unittest

import numpy as np
from PIL import Image, ImageDraw

from ocr_benchmark_runner import (
    LineBox,
    OcrBenchmarkRunner,
    OcrModelPaths,
    decode_token_ids,
    estimate_skew_degrees,
    extract_line_boxes,
    preprocess_page,
    rotate_rgb,
    split_wide_boxes,
)


class TestOcrBenchmarkRunner(unittest.TestCase):
    def test_preprocess_page_matches_dart_round_half_away_from_zero_on_4_3_camera_photo(self):
        # 1600x1200 (4:3) -> work 1280x960 -> detRatio=0.75 -> 960*0.75/32 = 22.5
        # Dart (22.5).round() == 23 -> det_height == 736 (not Python round-to-even 704).
        im = Image.new("RGB", (1600, 1200), (255, 255, 255))
        page = preprocess_page(im)
        self.assertEqual((page["work_width"], page["work_height"]), (1280, 960))
        self.assertEqual((page["det_width"], page["det_height"]), (960, 736))

    def test_extract_line_boxes_merges_same_row_blobs_top_to_bottom(self):
        prob = np.zeros((120, 160), dtype=np.float32)
        dark = np.zeros((120, 160), dtype=np.float32)
        prob[20:34, 15:60] = 0.9
        prob[20:34, 70:120] = 0.9
        dark[20:34, 15:125] = 180.0
        prob[75:90, 20:110] = 0.9
        dark[75:90, 20:110] = 180.0

        boxes = extract_line_boxes(prob, dark, work_w=320, work_h=240)
        self.assertEqual(len(boxes), 2)
        self.assertLess(boxes[0].top, boxes[1].top)
        self.assertGreater(boxes[0].right - boxes[0].left, 180)

    def test_runner_records_init_warmup_timings_and_writes_overlay(self):
        # Review Focus #3: separates session_init_ms and warmup from timed run_image
        runner = OcrBenchmarkRunner(enable_spelling=False)
        self.assertGreater(runner.session_init_ms["det"], 0.0)
        self.assertGreater(runner.session_init_ms["enc"], 0.0)
        self.assertGreater(runner.session_init_ms["dec"], 0.0)
        warmup_ms = runner.warmup(runs=1)
        self.assertGreater(warmup_ms, 0.0)

        with tempfile.TemporaryDirectory() as tmp:
            img_path = os.path.join(tmp, "sample.png")
            overlay_path = os.path.join(tmp, "overlay.png")
            im = Image.new("RGB", (640, 256), (250, 250, 250))
            draw = ImageDraw.Draw(im)
            draw.text((80, 100), "viet nam", fill=(20, 20, 20))
            im.save(img_path)

            res = runner.run_image(img_path, overlay_path=overlay_path)
            self.assertGreater(res.preprocess_ms, 0.0)
            self.assertGreater(res.det_ms, 0.0)
            self.assertGreaterEqual(res.total_ms, res.preprocess_ms + res.det_ms)
            self.assertTrue(os.path.exists(overlay_path))

    def test_decode_token_ids_skips_mask_pad_sos_and_stops_at_eos(self) -> None:
        # Review Focus #1
        vocab = ["<pad>", "<sos>", "<eos>", "*"] + [
            chr(0x21 + (i - 4) % 90) for i in range(4, 232)
        ] + [" "]
        vocab[10] = "a"
        vocab[11] = "b"
        vocab[12] = "c"
        self.assertEqual(
            decode_token_ids([1, 10, 3, 232, 0, 1, 11, 999, -1, 2, 12], vocab),
            "a b",
        )

    def test_runner_rejects_corrupt_vocab(self) -> None:
        # Review Focus #2
        with tempfile.TemporaryDirectory() as tmp:
            bad_vocab = os.path.join(tmp, "bad_vocab.txt")
            with open(bad_vocab, "w", encoding="utf-8") as f:
                f.write("<pad>\n<sos>\n<eos>\n")
            paths = OcrModelPaths(vocab_txt=bad_vocab)
            with self.assertRaises(ValueError):
                OcrBenchmarkRunner(paths=paths, enable_spelling=False)

    def test_extract_line_boxes_drops_nested_descender_box(self) -> None:
        det_w, det_h = 160, 120
        prob = np.zeros((det_h, det_w), dtype=np.float32)
        dark = np.zeros((det_h, det_w), dtype=np.float32)

        prob[10:26, 20:140] = 0.9
        dark[10:26, 20:140] = 180.0
        dark[26:54, 50:56] = 180.0
        prob[48:54, 50:62] = 0.9
        dark[48:54, 50:62] = 180.0

        boxes = extract_line_boxes(prob, dark, work_w=det_w, work_h=det_h)
        self.assertEqual(len(boxes), 1)

    def test_split_wide_boxes_cuts_over_wide_line_at_ink_gap(self) -> None:
        # 1200x40 box, aspect 30 > 16: ink everywhere except a 30-column gap at 600..629.
        dark = np.full((40, 1200), 180.0, dtype=np.float32)
        dark[:, 600:630] = 0.0
        boxes = split_wide_boxes(
            [LineBox(0, 0, 1200, 40)],
            clean_dark=dark,
            det_w=1200,
            det_h=40,
            work_w=1200,
            work_h=40,
            max_aspect=16,
        )
        self.assertEqual(boxes, [LineBox(0, 0, 600, 40), LineBox(600, 0, 1200, 40)])
        self.assertEqual(boxes[0].right, boxes[1].left)

    def test_split_wide_boxes_keeps_one_word_box_unchanged(self) -> None:
        dark = np.full((40, 80), 180.0, dtype=np.float32)
        dark[:, 40:70] = 0.0
        box = LineBox(0, 0, 80, 40)
        self.assertEqual(
            split_wide_boxes(
                [box], clean_dark=dark, det_w=80, det_h=40, work_w=80, work_h=40, max_aspect=16
            ),
            [box],
        )

    def test_split_wide_boxes_keeps_box_within_max_aspect_even_with_gap(self) -> None:
        # Very short box: 300x20 has aspect 15 <= 16, so it must not be split.
        dark = np.full((20, 300), 180.0, dtype=np.float32)
        dark[:, 140:170] = 0.0
        box = LineBox(0, 0, 300, 20)
        self.assertEqual(
            split_wide_boxes(
                [box], clean_dark=dark, det_w=300, det_h=20, work_w=300, work_h=20, max_aspect=16
            ),
            [box],
        )

    def test_split_wide_boxes_keeps_long_box_without_wide_enough_gap(self) -> None:
        # Gaps of 10 columns are below 0.6 * 40 = 24, so the box stays whole.
        dark = np.full((40, 1200), 180.0, dtype=np.float32)
        for start in (300, 600, 900):
            dark[:, start : start + 10] = 0.0
        box = LineBox(0, 0, 1200, 40)
        self.assertEqual(
            split_wide_boxes(
                [box], clean_dark=dark, det_w=1200, det_h=40, work_w=1200, work_h=40, max_aspect=16
            ),
            [box],
        )

    def test_split_wide_boxes_keeps_full_height_for_cut_pieces(self) -> None:
        # Guards the vertical extent only: pieces keep rows 0..40 when the diacritic
        # at rows 2..5 of column 100 sits in the first piece. Column 100 cannot be a
        # cut by itself (a one-column blank run is below 0.6 * height), so this setup
        # does not test the diacritic against a cut.
        dark = np.zeros((40, 1200), dtype=np.float32)
        dark[10:30, :] = 180.0
        dark[10:30, 600:630] = 0.0
        dark[10:30, 100] = 0.0
        dark[2:6, 100] = 180.0
        boxes = split_wide_boxes(
            [LineBox(0, 0, 1200, 40)],
            clean_dark=dark,
            det_w=1200,
            det_h=40,
            work_w=1200,
            work_h=40,
            max_aspect=16,
        )
        self.assertEqual(len(boxes), 2)
        self.assertTrue(boxes[0].left <= 100 < boxes[0].right)
        for piece in boxes:
            self.assertEqual((piece.top, piece.bottom), (0, 40))

    def test_split_wide_boxes_rejects_cut_that_leaves_tiny_right_piece(self) -> None:
        # Only blank run is columns 1130..1159 (30 >= 0.6 * 40). A cut there leaves a
        # 70-column right piece, below 2 * height = 80, so the box stays whole.
        dark = np.full((40, 1200), 180.0, dtype=np.float32)
        dark[:, 1130:1160] = 0.0
        box = LineBox(0, 0, 1200, 40)
        self.assertEqual(
            split_wide_boxes(
                [box], clean_dark=dark, det_w=1200, det_h=40, work_w=1200, work_h=40, max_aspect=16
            ),
            [box],
        )

    def test_split_wide_boxes_rejects_cut_that_leaves_tiny_piece(self) -> None:
        # Only blank run is at columns 20..49 (30 >= 0.6 * 40). A cut there leaves a
        # 49-column piece, below 2 * height = 80, so the box stays whole.
        dark = np.full((40, 1200), 180.0, dtype=np.float32)
        dark[:, 20:50] = 0.0
        box = LineBox(0, 0, 1200, 40)
        self.assertEqual(
            split_wide_boxes(
                [box], clean_dark=dark, det_w=1200, det_h=40, work_w=1200, work_h=40, max_aspect=16
            ),
            [box],
        )

    def test_split_wide_boxes_maps_work_columns_to_det_columns(self) -> None:
        # Det map is half the work size; a 15-column det gap at 300..314 is a 30-column work gap.
        dark = np.full((20, 600), 180.0, dtype=np.float32)
        dark[:, 300:315] = 0.0
        boxes = split_wide_boxes(
            [LineBox(0, 0, 1200, 40)],
            clean_dark=dark,
            det_w=600,
            det_h=20,
            work_w=1200,
            work_h=40,
            max_aspect=16,
        )
        self.assertEqual(boxes, [LineBox(0, 0, 600, 40), LineBox(600, 0, 1200, 40)])

    def test_split_wide_boxes_keeps_reading_order_and_disabled_mode(self) -> None:
        dark = np.full((70, 1200), 180.0, dtype=np.float32)
        dark[0:40, 600:630] = 0.0
        first = LineBox(0, 0, 1200, 40)
        second = LineBox(0, 50, 80, 70)
        dark[50:70, 0:80] = 180.0
        kwargs = dict(clean_dark=dark, det_w=1200, det_h=70, work_w=1200, work_h=70)
        self.assertEqual(
            split_wide_boxes([first, second], max_aspect=16, **kwargs),
            [LineBox(0, 0, 600, 40), LineBox(600, 0, 1200, 40), second],
        )
        self.assertEqual(split_wide_boxes([first], max_aspect=0, **kwargs), [first])

    def test_recognize_box_splits_wide_line_and_joins_pieces_with_space(self) -> None:
        runner = OcrBenchmarkRunner.__new__(OcrBenchmarkRunner)
        runner.max_line_aspect = 16
        shapes: list[tuple[int, ...]] = []

        def fake_recognize_line(tensor: np.ndarray) -> tuple[str, int, float, float]:
            shapes.append(tensor.shape)
            return f"piece{len(shapes)}", 1, 0.0, 0.0

        runner._recognize_line = fake_recognize_line
        dark = np.full((40, 1200), 180.0, dtype=np.float32)
        dark[:, 600:630] = 0.0
        page = {
            "clean_dark": dark,
            "det_width": 1200,
            "det_height": 40,
            "work_width": 1200,
            "work_height": 40,
            "work_rgb": np.zeros((40, 1200, 3), dtype=np.uint8),
        }

        text, steps, _, _ = runner._recognize_box(page, LineBox(0, 0, 1200, 40))
        self.assertEqual(len(shapes), 2)
        self.assertEqual(shapes[0], (1, 3, 32, 480))
        self.assertEqual(text, "piece1 piece2")
        self.assertEqual(steps, 2)

        runner.max_line_aspect = 0
        shapes.clear()
        text, _, _, _ = runner._recognize_box(page, LineBox(0, 0, 1200, 40))
        self.assertEqual(len(shapes), 1)
        self.assertEqual(text, "piece1")


def _text_like_page(seed: int = 3) -> Image.Image:
    rng = np.random.default_rng(seed)
    im = Image.new("RGB", (640, 480), (255, 255, 255))
    draw = ImageDraw.Draw(im)
    for row in range(60, 430, 40):
        x = 40
        while x < 580:
            w = int(rng.integers(20, 80))
            draw.rectangle([x, row, x + w, row + 14], fill=(20, 20, 20))
            x += w + int(rng.integers(8, 20))
    return im


def _dark_of(im: Image.Image) -> np.ndarray:
    return 255.0 - np.asarray(im.convert("L"), dtype=np.float32)


def _straight_grid_page() -> Image.Image:
    im = _text_like_page()
    draw = ImageDraw.Draw(im)
    for x in range(0, 640, 40):
        draw.line([(x, 0), (x, 479)], fill=(150, 150, 150), width=1)
    for y in range(0, 480, 40):
        draw.line([(0, y), (639, y)], fill=(150, 150, 150), width=1)
    return im


def _seeded_noise_image(seed: int = 5) -> Image.Image:
    rng = np.random.default_rng(seed)
    return Image.fromarray(rng.integers(0, 256, (480, 640, 3), dtype=np.uint8), "RGB")


class TestPageDeskew(unittest.TestCase):
    def test_estimate_skew_recovers_synthetic_tilt(self) -> None:
        # Sign convention: rotate_rgb(page, -3) is a clockwise 3 degree tilt
        # (same as tilt_degrees -3 in the manifests), so the estimate must be +3.
        page = _text_like_page()
        self.assertLess(abs(estimate_skew_degrees(_dark_of(page))), 0.75)
        tilted = rotate_rgb(page, -3.0)
        self.assertAlmostEqual(estimate_skew_degrees(_dark_of(tilted)), 3.0, delta=0.5)

    def test_blank_page_has_zero_skew(self) -> None:
        self.assertEqual(estimate_skew_degrees(np.zeros((480, 640), dtype=np.float32)), 0.0)
        white = Image.new("RGB", (640, 480), (255, 255, 255))
        self.assertEqual(estimate_skew_degrees(_dark_of(white)), 0.0)

    def test_seeded_noise_page_has_zero_skew(self) -> None:
        rng = np.random.default_rng(5)
        noise = rng.uniform(0.0, 255.0, (480, 640)).astype(np.float32)
        self.assertEqual(estimate_skew_degrees(noise), 0.0)
        self.assertEqual(estimate_skew_degrees(_dark_of(_seeded_noise_image())), 0.0)

    def test_straight_grid_page_is_not_rotated(self) -> None:
        angle = estimate_skew_degrees(_dark_of(_straight_grid_page()))
        self.assertLess(abs(angle), 0.75)

    def test_rotate_fills_corners_white(self) -> None:
        black = Image.new("RGB", (200, 100), (0, 0, 0))
        rotated = rotate_rgb(black, 5.0)
        self.assertEqual(rotated.getpixel((0, 0)), (255, 255, 255))
        self.assertEqual(rotated.getpixel((rotated.width - 1, rotated.height - 1)), (255, 255, 255))

    def test_deskew_off_keeps_tensors_byte_identical_to_pre_deskew_output(self) -> None:
        # Regression guard: sha256 of det_input recorded from the pre-deskew code
        # (seeded 900x600 page built as below) must not change when deskew is off.
        rng = np.random.default_rng(11)
        im = Image.new("RGB", (900, 600), (255, 255, 255))
        draw = ImageDraw.Draw(im)
        for row in range(40, 560, 40):
            x = 30
            while x < 820:
                w = int(rng.integers(20, 90))
                draw.rectangle([x, row, x + w, row + 14], fill=(20, 20, 20))
                x += w + int(rng.integers(8, 22))
        expected = "783de88f4c21d0a6a1db4284a72f3e48d0f07eddf6ba0683ec1c886a9cd21d34"
        for page in (preprocess_page(im), preprocess_page(im, deskew=False)):
            self.assertEqual(hashlib.sha256(page["det_input"].tobytes()).hexdigest(), expected)
            self.assertEqual(page["skew_degrees"], 0.0)

    def test_preprocess_deskew_estimates_tilt_and_rotates_page(self) -> None:
        tilted = rotate_rgb(_text_like_page(), -3.0)
        off = preprocess_page(tilted)
        on = preprocess_page(tilted, deskew=True)
        self.assertEqual(off["skew_degrees"], 0.0)
        self.assertAlmostEqual(on["skew_degrees"], 3.0, delta=0.5)
        self.assertFalse(np.array_equal(off["work_rgb"], on["work_rgb"]))

    def test_preprocess_deskew_leaves_straight_page_unrotated(self) -> None:
        page = _text_like_page()
        off = preprocess_page(page)
        on = preprocess_page(page, deskew=True)
        self.assertLess(abs(on["skew_degrees"]), 0.75)
        self.assertTrue(np.array_equal(off["work_rgb"], on["work_rgb"]))

    def test_runner_with_deskew_returns_empty_text_for_blank_and_noise_pages(self) -> None:
        runner = OcrBenchmarkRunner(deskew=True)
        with tempfile.TemporaryDirectory() as tmp:
            blank_path = os.path.join(tmp, "blank.png")
            noise_path = os.path.join(tmp, "noise.png")
            Image.new("RGB", (640, 256), (255, 255, 255)).save(blank_path)
            _seeded_noise_image().save(noise_path)
            self.assertEqual(runner.run_image(blank_path).raw_text, "")
            self.assertEqual(runner.run_image(noise_path).raw_text, "")


if __name__ == "__main__":
    unittest.main()
