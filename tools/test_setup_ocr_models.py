import hashlib
import os
import subprocess
import tempfile
import unittest
from unittest import mock

import setup_ocr_models as mod


def _write_bytes(path: str, data: bytes) -> tuple[int, str]:
    with open(path, "wb") as f:
        f.write(data)
    return len(data), hashlib.sha256(data).hexdigest()


class TestSetupOcrModels(unittest.TestCase):
    def test_stages_v2_artifacts_and_verifies_sha256(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            v2_dir = os.path.join(tmp, "v2_export")
            out_dir = os.path.join(tmp, "out")
            os.makedirs(v2_dir)
            os.makedirs(out_dir, exist_ok=True)

            det_bytes = b"det-onnx"
            enc_bytes = b"enc-v2-fp16"
            dec_bytes = b"dec-v2-fp16"
            vocab_bytes = b"<pad>\n<sos>\n<eos>\n*\n \n"

            det_sz, det_sha = _write_bytes(
                os.path.join(out_dir, "ch_PP-OCRv4_det_infer.onnx"), det_bytes
            )
            enc_sz, enc_sha = _write_bytes(
                os.path.join(v2_dir, "vietocr_encoder_fp16.onnx"), enc_bytes
            )
            dec_sz, dec_sha = _write_bytes(
                os.path.join(v2_dir, "vietocr_decoder_fp16.onnx"), dec_bytes
            )
            voc_sz, voc_sha = _write_bytes(
                os.path.join(v2_dir, "vietocr_vocab.txt"), vocab_bytes
            )

            mock_artifacts = [
                {
                    "filename": "ch_PP-OCRv4_det_infer.onnx",
                    "size": det_sz,
                    "sha256": det_sha,
                    "url": "https://example.invalid/det",
                },
                {
                    "filename": "vietocr_encoder_fp16.onnx",
                    "v2_local_name": "vietocr_encoder_fp16.onnx",
                    "size": enc_sz,
                    "sha256": enc_sha,
                },
                {
                    "filename": "vietocr_decoder_fp16.onnx",
                    "v2_local_name": "vietocr_decoder_fp16.onnx",
                    "size": dec_sz,
                    "sha256": dec_sha,
                },
                {
                    "filename": "vietocr_vocab.txt",
                    "v2_local_name": "vietocr_vocab.txt",
                    "size": voc_sz,
                    "sha256": voc_sha,
                },
            ]
            with mock.patch.object(mod, "V2_OCR_ARTIFACTS", mock_artifacts):
                sizes = mod.setup_ocr_models(
                    out_dir=out_dir, source="v2", v2_export_dir=v2_dir
                )

            self.assertEqual(sizes["vietocr_encoder_fp16.onnx"], enc_sz)
            self.assertEqual(sizes["vietocr_decoder_fp16.onnx"], dec_sz)
            self.assertEqual(
                mod.compute_sha256(os.path.join(out_dir, "vietocr_encoder_fp16.onnx")),
                enc_sha,
            )

    def test_v2_source_fails_loudly_when_export_missing_never_falls_back(self) -> None:
        # Review Focus #3
        with tempfile.TemporaryDirectory() as tmp:
            out_dir = os.path.join(tmp, "out")
            missing_v2 = os.path.join(tmp, "does_not_exist")
            missing_cache = os.path.join(tmp, "no_cache")
            with (
                mock.patch.object(mod, "SCRATCH_CACHE_DIR", missing_cache),
                mock.patch.object(
                    mod,
                    "_download_file",
                    side_effect=AssertionError("unexpected download before checking v2_export_dir"),
                ),
            ):
                with self.assertRaises(FileNotFoundError):
                    mod.setup_ocr_models(
                        out_dir=out_dir, source="v2", v2_export_dir=missing_v2
                    )

    def test_v2_source_rejects_corrupt_checksum(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            v2_dir = os.path.join(tmp, "v2_export")
            out_dir = os.path.join(tmp, "out")
            os.makedirs(v2_dir)
            os.makedirs(out_dir)
            _write_bytes(
                os.path.join(v2_dir, "vietocr_encoder_fp16.onnx"), b"wrong-bytes"
            )
            mock_artifacts = [
                {
                    "filename": "vietocr_encoder_fp16.onnx",
                    "v2_local_name": "vietocr_encoder_fp16.onnx",
                    "size": 11,
                    "sha256": "0" * 64,
                },
            ]
            with mock.patch.object(mod, "V2_OCR_ARTIFACTS", mock_artifacts):
                with self.assertRaises(RuntimeError):
                    mod.setup_ocr_models(
                        out_dir=out_dir, source="v2", v2_export_dir=v2_dir
                    )

    def test_gitignore_excludes_training_folder_and_onnx_binaries(self) -> None:
        # Review Focus #4
        res = subprocess.run(
            [
                "git",
                "check-ignore",
                "vietocr_htr_v2/weights/best_real_cer.pth",
                "assets/models/ocr/vietocr_encoder_fp16.onnx",
                "assets/models/spelling_best_int8.onnx",
            ],
            cwd=mod.REPO_ROOT,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(res.returncode, 0, msg=res.stderr)
        ignored = set(res.stdout.splitlines())
        self.assertIn("vietocr_htr_v2/weights/best_real_cer.pth", ignored)
        self.assertIn("assets/models/ocr/vietocr_encoder_fp16.onnx", ignored)
        self.assertIn("assets/models/spelling_best_int8.onnx", ignored)


if __name__ == "__main__":
    unittest.main()
