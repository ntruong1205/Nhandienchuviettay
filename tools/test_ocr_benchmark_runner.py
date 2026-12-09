import hashlib
import math
import os
import tempfile
import unittest
from types import SimpleNamespace

import numpy as np
from PIL import Image, ImageDraw

from ocr_benchmark_runner import (
    LineBox,
    OcrBenchmarkRunner,
    beam_search_decode,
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


class _ScriptedDecoderSession:
    """Fake decoder session: returns log-probs from a table keyed by the token prefix.

    Prefixes missing from the table end the sequence (eos has probability 1).
    """

    def __init__(self, table: dict[tuple[int, ...], dict[int, float]]) -> None:
        self.table = table

    def get_inputs(self) -> list[SimpleNamespace]:
        return [SimpleNamespace(name="tokens"), SimpleNamespace(name="memory")]

    def run(self, _outputs, feed):
        prefix = tuple(int(t) for t in feed["tokens"].reshape(-1))
        return [_scripted_logp(self.table, prefix).reshape(1, -1)]


class _FakeEncoderSession:
    def get_inputs(self) -> list[SimpleNamespace]:
        return [SimpleNamespace(name="image")]

    def run(self, _outputs, _feed):
        return [np.zeros((1, 1, 256), dtype=np.float32)]


_BEAM_VOCAB = ["<pad>", "<sos>", "<eos>", "<mask>", "A", "B", "C", "D"]
_BEAM_SOS, _BEAM_EOS = 1, 2
_BEAM_MAIN_TABLE: dict[tuple[int, ...], dict[int, float]] = {
    (1,): {4: 0.55, 5: 0.45},
    (1, 4): {2: 0.26, 6: 0.25, 7: 0.25, 5: 0.24},
    (1, 5): {2: 0.9, **{t: 0.1 / 7 for t in (0, 1, 3, 4, 5, 6, 7)}},
}


def _scripted_logp(table: dict[tuple[int, ...], dict[int, float]], prefix: tuple[int, ...]) -> np.ndarray:
    probs = table.get(prefix, {_BEAM_EOS: 1.0})
    logp = np.full(len(_BEAM_VOCAB), -np.inf, dtype=np.float32)
    for token, p in probs.items():
        logp[token] = np.float32(math.log(p))
    return logp


def _scripted_score_fn(table: dict[tuple[int, ...], dict[int, float]]):
    return lambda prefix: _scripted_logp(table, tuple(prefix))


def _greedy_reference_ids(score_fn, max_steps: int) -> list[int]:
    ids = [_BEAM_SOS]
    for _ in range(max_steps):
        best = int(np.argmax(score_fn(list(ids))))
        if best == _BEAM_EOS:
            break
        ids.append(best)
    return ids


class TestBeamSearchDecode(unittest.TestCase):
    def test_beam_one_is_greedy_and_beam_two_finds_better_branch(self) -> None:
        score = _scripted_score_fn(_BEAM_MAIN_TABLE)
        self.assertEqual(beam_search_decode(score, 1, 8, _BEAM_SOS, _BEAM_EOS), [1, 4])
        self.assertEqual(beam_search_decode(score, 2, 8, _BEAM_SOS, _BEAM_EOS), [1, 5])

    def test_beam_one_matches_greedy_reference_ids(self) -> None:
        score = _scripted_score_fn(_BEAM_MAIN_TABLE)
        self.assertEqual(
            beam_search_decode(score, 1, 8, _BEAM_SOS, _BEAM_EOS),
            _greedy_reference_ids(score, 8),
        )

    def test_eos_first_step_returns_only_sos(self) -> None:
        table = {(1,): {2: 0.7, 4: 0.3}}
        score = _scripted_score_fn(table)
        for width in (1, 2, 3):
            self.assertEqual(beam_search_decode(score, width, 8, _BEAM_SOS, _BEAM_EOS), [1])

    def test_banned_ids_never_chosen_even_when_most_probable(self) -> None:
        table = {(1,): {0: 0.6, 3: 0.3, 4: 0.1}, (1, 4): {2: 1.0}}
        score = _scripted_score_fn(table)
        for width in (1, 2, 3):
            ids = beam_search_decode(score, width, 8, _BEAM_SOS, _BEAM_EOS)
            self.assertEqual(ids, [1, 4], msg=f"beam_width={width}")
            self.assertFalse({0, 3} & set(ids))

    def test_equal_score_branches_are_deterministic_and_prefer_smaller_token(self) -> None:
        table = {(1,): {6: 0.5, 7: 0.5}, (1, 6): {2: 1.0}, (1, 7): {2: 1.0}}
        score = _scripted_score_fn(table)
        results = {tuple(beam_search_decode(score, 2, 8, _BEAM_SOS, _BEAM_EOS)) for _ in range(5)}
        self.assertEqual(results, {(1, 6)})
        self.assertEqual(beam_search_decode(score, 1, 8, _BEAM_SOS, _BEAM_EOS), [1, 6])

    def test_length_penalty_lets_longer_hypothesis_win_only_when_enabled(self) -> None:
        # Raw scores: [1,4] = -1.0217 (1 token), [1,5,6] = -1.0498 (2 tokens).
        # Penalty 0.6 divides by ((5 + tokens) / 6) ** 0.6: 1.0 and 1.0969.
        table = {
            (1,): {4: 0.6, 5: 0.4},
            (1, 4): {2: 0.6, 6: 0.4},
            (1, 5): {6: 0.875, 7: 0.125},
            (1, 5, 6): {2: 1.0},
        }
        score = _scripted_score_fn(table)
        self.assertEqual(beam_search_decode(score, 2, 8, _BEAM_SOS, _BEAM_EOS, length_penalty=0.0), [1, 4])
        self.assertEqual(beam_search_decode(score, 2, 8, _BEAM_SOS, _BEAM_EOS), [1, 5, 6])

    def test_rejects_non_positive_beam_width(self) -> None:
        with self.assertRaises(ValueError):
            beam_search_decode(_scripted_score_fn(_BEAM_MAIN_TABLE), 0, 8, _BEAM_SOS, _BEAM_EOS)

    def test_cross_beam_tie_keeps_smaller_token_first_at_each_step(self) -> None:
        # Every step ties on score. The smaller token (4 before 5, then 6 before 7)
        # decides the order, so the surviving branch is [1, 5, 6], not [1, 4, 7].
        table = {(1,): {4: 0.5, 5: 0.5}, (1, 4): {7: 1.0}, (1, 5): {6: 1.0}}
        score = _scripted_score_fn(table)
        self.assertEqual(beam_search_decode(score, 2, 8, _BEAM_SOS, _BEAM_EOS), [1, 5, 6])

    def test_max_steps_exhaustion_returns_best_active_hypothesis(self) -> None:
        # No eos is ever emitted; with max_steps=2 the decode stops and returns the
        # active hypothesis (no eos, no error).
        table = {(1,): {4: 1.0}, (1, 4): {4: 1.0}, (1, 4, 4): {4: 1.0}}
        score = _scripted_score_fn(table)
        self.assertEqual(beam_search_decode(score, 1, 2, _BEAM_SOS, _BEAM_EOS), [1, 4, 4])
        self.assertEqual(beam_search_decode(score, 3, 2, _BEAM_SOS, _BEAM_EOS), [1, 4, 4])

    def test_beam_width_larger_than_usable_tokens_matches_small_beam(self) -> None:
        # Only tokens 4 and 5 have finite log-probs after sos (banned ids excluded).
        # A width of 10 must not crash and must give the same result as width 2.
        table = {(1,): {4: 0.6, 5: 0.4}, (1, 4): {2: 1.0}, (1, 5): {2: 1.0}}
        score = _scripted_score_fn(table)
        self.assertEqual(beam_search_decode(score, 10, 8, _BEAM_SOS, _BEAM_EOS), [1, 4])
        self.assertEqual(beam_search_decode(score, 2, 8, _BEAM_SOS, _BEAM_EOS), [1, 4])


class TestBeamSearchRunner(unittest.TestCase):
    def _runner(self, table: dict[tuple[int, ...], dict[int, float]], beam_width: int) -> OcrBenchmarkRunner:
        runner = OcrBenchmarkRunner.__new__(OcrBenchmarkRunner)
        runner.enc_session = _FakeEncoderSession()
        runner.dec_session = _ScriptedDecoderSession(table)
        runner.vocab = _BEAM_VOCAB
        runner.max_decode_steps = 8
        runner.beam_width = beam_width
        runner.ban_special = False
        return runner

    def test_beam_width_one_keeps_greedy_text_and_steps(self) -> None:
        runner = self._runner(_BEAM_MAIN_TABLE, beam_width=1)
        text, steps, _, _ = runner._recognize_line(np.zeros((1, 3, 32, 8), dtype=np.float32))
        self.assertEqual(text, "A")
        self.assertEqual(steps, 2)

    def test_ban_special_greedy_never_emits_pad_sos_or_mask(self) -> None:
        table = {(1,): {0: 0.6, 3: 0.3, 4: 0.1}, (1, 4): {2: 1.0}}
        runner = self._runner(table, beam_width=1)
        runner.ban_special = True
        text, steps, _, _ = runner._recognize_line(np.zeros((1, 3, 32, 8), dtype=np.float32))
        self.assertEqual(text, "A")
        self.assertEqual(steps, 2)

    def test_beam_width_two_decodes_through_beam_search_and_counts_calls(self) -> None:
        runner = self._runner(_BEAM_MAIN_TABLE, beam_width=2)
        text, steps, _, _ = runner._recognize_line(np.zeros((1, 3, 32, 8), dtype=np.float32))
        self.assertEqual(text, "B")
        self.assertEqual(steps, 3)


if __name__ == "__main__":
    unittest.main()
