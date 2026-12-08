"""Stage or download offline OCR ONNX models and VietOCR vocab into assets/models/ocr/."""

from __future__ import annotations

import argparse
import hashlib
import os
import shutil
import urllib.request

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(TOOLS_DIR)
DEFAULT_OUT_DIR = os.path.join(REPO_ROOT, "assets", "models", "ocr")
DEFAULT_V2_EXPORT_DIR = os.path.join(REPO_ROOT, "vietocr_htr_v2", "export")
SCRATCH_CACHE_DIR = (
    r"C:\Users\sonnh\.gemini\antigravity\brain\e841c6e2-d26a-45e4-bf7c-7f561513e163\scratch\vietocr_test"
)

V2_OCR_ARTIFACTS = [
    {
        "filename": "ch_PP-OCRv4_det_infer.onnx",
        "size": 4745517,
        "sha256": "d2a7720d45a54257208b1e13e36a8479894cb74155a5efe29462512d42f49da9",
        "url": "https://huggingface.co/SWHL/RapidOCR/resolve/main/PP-OCRv4/ch_PP-OCRv4_det_infer.onnx",
    },
    {
        "filename": "vietocr_encoder_fp16.onnx",
        "v2_local_name": "vietocr_encoder_fp16.onnx",
        "size": 56687030,
        "sha256": "aa3881df96484d3de7c3c710f66bd7933ab2975be0c66670717568e10bd37454",
    },
    {
        "filename": "vietocr_decoder_fp16.onnx",
        "v2_local_name": "vietocr_decoder_fp16.onnx",
        "size": 19813326,
        "sha256": "8de90a3daca212b43372f2eb491db3cc99a1c48a940d3805628d94972940326f",
    },
    {
        "filename": "vietocr_vocab.txt",
        "v2_local_name": "vietocr_vocab.txt",
        "size": 701,
        "sha256": "17f72cc46a4c2ac47bde547964df342d5b110eb325b3018940df173f43438da1",
    },
]

BASELINE_OCR_ARTIFACTS = [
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

# Backwards-compatible alias for any external caller
OCR_ARTIFACTS = BASELINE_OCR_ARTIFACTS


def compute_sha256(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def _download_file(url: str, dest: str) -> None:
    tmp = f"{dest}.tmp"
    req = urllib.request.Request(url, headers={"User-Agent": "nhandienchuviettay-setup/1.0"})
    try:
        with urllib.request.urlopen(req, timeout=120) as resp, open(tmp, "wb") as out:
            while True:
                chunk = resp.read(1024 * 1024)
                if not chunk:
                    break
                out.write(chunk)
        os.replace(tmp, dest)
    except Exception:
        if os.path.exists(tmp):
            os.remove(tmp)
        raise


def _copy_atomic(src: str, dest: str, expected_size: int, expected_sha256: str | None) -> None:
    tmp = f"{dest}.tmp"
    try:
        shutil.copy2(src, tmp)
        actual_size = os.path.getsize(tmp)
        if actual_size != expected_size:
            raise RuntimeError(
                f"Size mismatch for {os.path.basename(dest)}: expected {expected_size}, got {actual_size}"
            )
        if expected_sha256 is not None:
            actual_sha = compute_sha256(tmp)
            if actual_sha != expected_sha256:
                raise RuntimeError(
                    f"SHA-256 mismatch for {os.path.basename(dest)}: "
                    f"expected {expected_sha256}, got {actual_sha}"
                )
        os.replace(tmp, dest)
    except Exception:
        if os.path.exists(tmp):
            os.remove(tmp)
        raise


def _matches_expected(path: str, expected_size: int, expected_sha256: str | None) -> bool:
    if not os.path.exists(path) or os.path.getsize(path) != expected_size:
        return False
    if expected_sha256 is None:
        return True
    return compute_sha256(path) == expected_sha256


def _setup_v2(out_dir: str, v2_export_dir: str, verify_sha256: bool) -> dict[str, int]:
    for item in V2_OCR_ARTIFACTS:
        v2_name = item.get("v2_local_name")
        if v2_name is None:
            continue
        dest = os.path.join(out_dir, item["filename"])
        expected_size = item["size"]
        expected_sha = item.get("sha256") if verify_sha256 else None
        if _matches_expected(dest, expected_size, expected_sha):
            continue
        src = os.path.join(v2_export_dir, v2_name)
        if not os.path.exists(src):
            raise FileNotFoundError(
                f"Missing v2 export artifact '{src}'. Ensure vietocr_htr_v2/export/ is present, "
                "or pass --source baseline explicitly."
            )

    sizes: dict[str, int] = {}
    for item in V2_OCR_ARTIFACTS:
        filename = item["filename"]
        dest = os.path.join(out_dir, filename)
        expected_size = item["size"]
        expected_sha = item.get("sha256") if verify_sha256 else None

        if _matches_expected(dest, expected_size, expected_sha):
            sizes[filename] = expected_size
            print(f"[ok] {filename} ({expected_size} bytes)")
            continue

        v2_name = item.get("v2_local_name")
        if v2_name is not None:
            src = os.path.join(v2_export_dir, v2_name)
            if not os.path.exists(src):
                raise FileNotFoundError(
                    f"Missing v2 export artifact '{src}'. Ensure vietocr_htr_v2/export/ is present, "
                    "or pass --source baseline explicitly."
                )
            print(f"[copy-v2] {filename} from {src}...")
            _copy_atomic(src, dest, expected_size, expected_sha)
        else:
            cached = os.path.join(SCRATCH_CACHE_DIR, filename)
            if _matches_expected(cached, expected_size, expected_sha):
                print(f"[copy] {filename} from local cache...")
                _copy_atomic(cached, dest, expected_size, expected_sha)
            else:
                print(f"[download] {filename} from {item['url']}...")
                _download_file(item["url"], dest)
                actual_size = os.path.getsize(dest)
                if actual_size != expected_size:
                    raise RuntimeError(
                        f"Size mismatch for {filename}: expected {expected_size}, got {actual_size}"
                    )
                if expected_sha is not None:
                    actual_sha = compute_sha256(dest)
                    if actual_sha != expected_sha:
                        raise RuntimeError(
                            f"SHA-256 mismatch for {filename}: expected {expected_sha}, got {actual_sha}"
                        )

        sizes[filename] = expected_size
        print(f"[done] {filename} ({expected_size} bytes)")
    return sizes


def _setup_baseline(out_dir: str) -> dict[str, int]:
    sizes: dict[str, int] = {}
    for item in BASELINE_OCR_ARTIFACTS:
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


def setup_ocr_models(
    out_dir: str = DEFAULT_OUT_DIR,
    *,
    source: str = "v2",
    v2_export_dir: str = DEFAULT_V2_EXPORT_DIR,
    verify_sha256: bool = True,
) -> dict[str, int]:
    os.makedirs(out_dir, exist_ok=True)
    if source == "v2":
        return _setup_v2(out_dir, v2_export_dir, verify_sha256=verify_sha256)
    if source == "baseline":
        return _setup_baseline(out_dir)
    raise ValueError(f"Unsupported OCR model source: {source!r}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default=DEFAULT_OUT_DIR)
    parser.add_argument("--source", choices=("v2", "baseline"), default="v2")
    parser.add_argument("--v2-export-dir", default=DEFAULT_V2_EXPORT_DIR)
    args = parser.parse_args()
    setup_ocr_models(
        out_dir=args.out_dir,
        source=args.source,
        v2_export_dir=args.v2_export_dir,
    )


if __name__ == "__main__":
    main()
