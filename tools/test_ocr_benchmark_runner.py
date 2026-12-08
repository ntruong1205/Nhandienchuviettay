import os
import tempfile
import unittest

import numpy as np
from PIL import Image, ImageDraw

from ocr_benchmark_runner import (
    OcrBenchmarkRunner,
    OcrModelPaths,
    decode_token_ids,
    extract_line_boxes,
    preprocess_page,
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


if __name__ == "__main__":
    unittest.main()
