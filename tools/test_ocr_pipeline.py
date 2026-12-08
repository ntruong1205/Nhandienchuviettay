"""Smoke verification for offline OCR model artifacts (DBNet + VietOCR ONNX)."""

from __future__ import annotations

import os
import unittest
from collections import deque

import numpy as np
import onnxruntime as ort
from PIL import Image, ImageDraw

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(TOOLS_DIR)
OCR_DIR = os.path.join(REPO_ROOT, "assets", "models", "ocr")


def _box_sum_1d(arr: np.ndarray, r: int, axis: int) -> np.ndarray:
    k = 2 * r + 1
    if axis == 1:
        p = np.pad(arr, ((0, 0), (r, r)), mode="edge")
        cs = np.cumsum(np.pad(p, ((0, 0), (1, 0)), mode="constant"), axis=1)
        return cs[:, k:] - cs[:, :-k]
    p = np.pad(arr, ((r, r), (0, 0)), mode="edge")
    cs = np.cumsum(np.pad(p, ((1, 0), (0, 0)), mode="constant"), axis=0)
    return cs[k:, :] - cs[:-k, :]


def _suppress_grid(gray: np.ndarray) -> np.ndarray:
    rh, rw = gray.shape
    bg = _box_sum_1d(_box_sum_1d(gray, 24, 1) / 49.0, 24, 0) / 49.0
    dark = np.clip(bg - gray, 0, 255)

    d_hmax = np.maximum.reduce(
        [np.pad(dark, ((2, 2), (0, 0)), mode="edge")[i : i + rh, :] for i in range(5)]
    )
    h_mask = (d_hmax > 18).astype(np.float32)
    h_cnt = _box_sum_1d(h_mask, 35, 1)
    h_sum = _box_sum_1d(d_hmax * h_mask, 35, 1)
    h_line = np.where(h_cnt >= 48, h_sum / np.maximum(h_cnt, 1.0), 0.0)

    d_vmax = np.maximum.reduce(
        [np.pad(dark, ((0, 0), (2, 2)), mode="edge")[:, i : i + rw] for i in range(5)]
    )
    v_mask = (d_vmax > 18).astype(np.float32)
    v_cnt = _box_sum_1d(v_mask, 35, 0)
    v_sum = _box_sum_1d(d_vmax * v_mask, 35, 0)
    v_line = np.where(v_cnt >= 48, v_sum / np.maximum(v_cnt, 1.0), 0.0)

    no_grid = np.clip(dark - np.maximum(h_line, v_line) * 1.15, 0, 255)
    nb_cnt = _box_sum_1d(
        _box_sum_1d((no_grid > 20).astype(np.float32), 1, 1), 1, 0
    )
    return np.where((nb_cnt >= 5) | (no_grid > 130), no_grid, 0.0)


class TestOfflineOcrPipeline(unittest.TestCase):
    def test_ocr_artifacts_and_inference_smoke(self) -> None:
        det_path = os.path.join(OCR_DIR, "ch_PP-OCRv4_det_infer.onnx")
        enc_path = os.path.join(OCR_DIR, "vietocr_encoder_fp16.onnx")
        dec_path = os.path.join(OCR_DIR, "vietocr_decoder_fp16.onnx")
        vocab_path = os.path.join(OCR_DIR, "vietocr_vocab.txt")

        for p in (det_path, enc_path, dec_path, vocab_path):
            self.assertTrue(os.path.exists(p), f"Missing OCR artifact: {p}")

        with open(vocab_path, encoding="utf-8") as f:
            vocab = f.read().splitlines()
        self.assertEqual(len(vocab), 233)
        self.assertEqual(vocab[0], "<pad>")
        self.assertEqual(vocab[1], "<sos>")
        self.assertEqual(vocab[2], "<eos>")

        det = ort.InferenceSession(det_path, providers=["CPUExecutionProvider"])
        enc = ort.InferenceSession(enc_path, providers=["CPUExecutionProvider"])
        dec = ort.InferenceSession(dec_path, providers=["CPUExecutionProvider"])

        # Synthetic grid paper + printed-like dark text band smoke check
        img = Image.new("RGB", (640, 256), (250, 250, 250))
        draw = ImageDraw.Draw(img)
        for gx in range(0, 640, 32):
            draw.line([(gx, 0), (gx, 256)], fill=(150, 150, 150), width=1)
        for gy in range(0, 256, 32):
            draw.line([(0, gy), (640, gy)], fill=(150, 150, 150), width=1)
        draw.text((80, 100), "viet nam", fill=(20, 20, 20))

        clean_dark = _suppress_grid(np.asarray(img.convert("L"), dtype=np.float32))
        clean_rgb = np.clip(255.0 - clean_dark, 0, 255) / 255.0
        x_det = np.stack(
            [
                (clean_rgb - 0.485) / 0.229,
                (clean_rgb - 0.456) / 0.224,
                (clean_rgb - 0.406) / 0.225,
            ],
            axis=0,
        )[None].astype(np.float32)

        prob = det.run(None, {det.get_inputs()[0].name: x_det})[0][0, 0]
        self.assertEqual(prob.shape, (256, 640))

        # Check encoder + decoder runs cleanly on a line crop
        crop = img.crop((60, 88, 220, 132))
        w = max(32, int(round(32 * crop.width / crop.height)))
        x_rec = (
            np.asarray(crop.resize((w, 32), Image.Resampling.BICUBIC), np.float32)
            / 255.0
        ).transpose(2, 0, 1)[None]
        mem = enc.run(None, {enc.get_inputs()[0].name: x_rec})[0]
        logits = dec.run(
            None,
            {
                dec.get_inputs()[0].name: np.array([[1]], dtype=np.int64),
                dec.get_inputs()[1].name: mem,
            },
        )[0]
        self.assertEqual(logits.shape[-1], 233)


if __name__ == "__main__":
    unittest.main()
