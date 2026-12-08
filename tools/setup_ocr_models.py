"""Download or stage offline OCR ONNX models and VietOCR vocab into assets/models/ocr/."""

from __future__ import annotations

import argparse
import os
import shutil
import urllib.request

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(TOOLS_DIR)
DEFAULT_OUT_DIR = os.path.join(REPO_ROOT, "assets", "models", "ocr")
SCRATCH_CACHE_DIR = (
    r"C:\Users\sonnh\.gemini\antigravity\brain\e841c6e2-d26a-45e4-bf7c-7f561513e163\scratch\vietocr_test"
)

OCR_ARTIFACTS = [
    {
        "filename": "ch_PP-OCRv4_det_infer.onnx",
        "local_name": "ch_PP-OCRv4_det_infer.onnx",
        "size": 4745517,
        "url": "https://huggingface.co/SWHL/RapidOCR/resolve/main/PP-OCRv4/ch_PP-OCRv4_det_infer.onnx",
    },
    {
        "filename": "vietocr_encoder_fp16.onnx",
        "local_name": "encoder_fp16.onnx",
        "size": 56840986,
        "url": "https://huggingface.co/vudang449/vietocr-vietnamese-handwriting/resolve/main/encoder_fp16.onnx",
    },
    {
        "filename": "vietocr_decoder_fp16.onnx",
        "local_name": "decoder_fp16.onnx",
        "size": 20200927,
        "url": "https://huggingface.co/vudang449/vietocr-vietnamese-handwriting/resolve/main/decoder_fp16.onnx",
    },
    {
        "filename": "vietocr_vocab.txt",
        "local_name": "vocab.txt",
        "size": 701,
        "url": "https://huggingface.co/vudang449/vietocr-vietnamese-handwriting/resolve/main/vocab.txt",
    },
]


def _download_file(url: str, dest: str) -> None:
    tmp = f"{dest}.tmp"
    req = urllib.request.Request(url, headers={"User-Agent": "nhandienchuviettay-setup/1.0"})
    with urllib.request.urlopen(req, timeout=120) as resp, open(tmp, "wb") as out:
        while True:
            chunk = resp.read(1024 * 1024)
            if not chunk:
                break
            out.write(chunk)
    os.replace(tmp, dest)


def setup_ocr_models(out_dir: str = DEFAULT_OUT_DIR) -> dict[str, int]:
    os.makedirs(out_dir, exist_ok=True)
    sizes: dict[str, int] = {}

    for item in OCR_ARTIFACTS:
        dest = os.path.join(out_dir, item["filename"])
        expected = item["size"]
        if os.path.exists(dest) and os.path.getsize(dest) == expected:
            sizes[item["filename"]] = expected
            print(f"[ok] {item['filename']} ({expected} bytes)")
            continue

        cached = os.path.join(SCRATCH_CACHE_DIR, item["local_name"])
        if os.path.exists(cached) and os.path.getsize(cached) == expected:
            print(f"[copy] {item['filename']} from local cache...")
            shutil.copy2(cached, dest)
        else:
            print(f"[download] {item['filename']} from {item['url']}...")
            _download_file(item["url"], dest)

        actual = os.path.getsize(dest)
        if actual != expected:
            raise RuntimeError(
                f"Size mismatch for {item['filename']}: expected {expected}, got {actual}"
            )
        sizes[item["filename"]] = actual
        print(f"[done] {item['filename']} ({actual} bytes)")

    return sizes


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default=DEFAULT_OUT_DIR)
    args = parser.parse_args()
    setup_ocr_models(out_dir=args.out_dir)


if __name__ == "__main__":
    main()
