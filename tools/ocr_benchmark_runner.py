"""Exact-parity Python benchmark runner for DBNet + VietOCR ONNX (+ optional spelling)."""

from __future__ import annotations

import json
import math
import os
import re
import time
import unicodedata
from collections import deque
from dataclasses import dataclass

import numpy as np
import onnxruntime as ort
from PIL import Image, ImageDraw, ImageFont, ImageOps

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(TOOLS_DIR)

_MAX_WORK_SIDE = 1280
_MAX_DET_SIDE = 960
_BG_RADIUS = 24
_LINE_RADIUS = 35
_PAD_ID = 0
_SOS_ID = 1
_EOS_ID = 2
_MASK_ID = 3


def decode_token_ids(ids: list[int], vocab: list[str]) -> str:
    start_index = 1 if (ids and ids[0] == _SOS_ID) else 0
    chars: list[str] = []
    for token_id in ids[start_index:]:
        if token_id == _EOS_ID:
            break
        if token_id in (_PAD_ID, _SOS_ID, _MASK_ID):
            continue
        if 0 <= token_id < len(vocab):
            chars.append(vocab[token_id])
    return "".join(chars)

def _length_normalized(score: float, ids: list[int], length_penalty: float) -> float:
    emitted = len(ids) - 1
    return score / (((5 + emitted) / 6) ** length_penalty)


def beam_search_decode(
    score_fn,
    beam_width: int,
    max_steps: int,
    sos_id: int,
    eos_id: int,
    banned_ids=(_PAD_ID, _SOS_ID, _MASK_ID),
    length_penalty: float = 0.6,
) -> list[int]:
    """Beam search over token ids; returns ids starting with sos_id, without eos_id.

    score_fn(prefix) returns log-probs over the vocabulary for the next token.
    Each step ranks all non-banned expansions of the active beams by total log-prob
    (ties: smaller token id, then earlier beam) and keeps the top beam_width.
    An expansion that emits eos_id finishes its hypothesis; the others stay active.
    The final choice maximises the length-normalised score.
    """
    if beam_width < 1:
        raise ValueError("beam_width must be >= 1")
    banned = frozenset(banned_ids)
    active: list[tuple[float, list[int]]] = [(0.0, [sos_id])]
    finished: list[tuple[float, list[int]]] = []
    for _ in range(max_steps):
        if not active:
            break
        expansions: list[tuple[float, int, int]] = []
        for beam_index, (score, ids) in enumerate(active):
            logp = np.asarray(score_fn(list(ids)), dtype=np.float64)
            for token in range(len(logp)):
                if token in banned or not math.isfinite(float(logp[token])):
                    continue
                expansions.append((score + float(logp[token]), token, beam_index))
        expansions.sort(key=lambda e: (-e[0], e[1], e[2]))
        next_active: list[tuple[float, list[int]]] = []
        for total, token, beam_index in expansions[:beam_width]:
            ids = active[beam_index][1]
            if token == eos_id:
                finished.append((total, ids))
            else:
                next_active.append((total, ids + [token]))
        active = next_active
    pool = finished + active
    if not pool:
        return [sos_id]
    best_score, best_ids = pool[0]
    best_norm = _length_normalized(best_score, best_ids, length_penalty)
    for score, ids in pool[1:]:
        norm = _length_normalized(score, ids, length_penalty)
        if norm > best_norm:
            best_norm, best_ids = norm, ids
    return list(best_ids)


_TONE_NORM = (
    ("òa", "oà"),
    ("óa", "oá"),
    ("ỏa", "oả"),
    ("õa", "oã"),
    ("ọa", "oạ"),
    ("òe", "oè"),
    ("óe", "oé"),
    ("ỏe", "oẻ"),
    ("õe", "oẽ"),
    ("ọe", "oẹ"),
    ("ùy", "uỳ"),
    ("úy", "uý"),
    ("ủy", "uỷ"),
    ("ũy", "uỹ"),
    ("ụy", "uỵ"),
)
_PUNCT_RE = re.compile(r"""([!"#$%&'()*+,\-./:;<=>?@\[\\\]^_`{|}~“”‘’…–])""")
_SENTENCE_SPLITTERS = {".", "!", "?", ";"}


@dataclass(frozen=True)
class OcrModelPaths:
    det_onnx: str = os.path.join(
        REPO_ROOT, "assets", "models", "ocr", "ch_PP-OCRv4_det_infer.onnx"
    )
    enc_onnx: str = os.path.join(
        REPO_ROOT, "assets", "models", "ocr", "vietocr_encoder_fp16.onnx"
    )
    dec_onnx: str = os.path.join(
        REPO_ROOT, "assets", "models", "ocr", "vietocr_decoder_fp16.onnx"
    )
    vocab_txt: str = os.path.join(
        REPO_ROOT, "assets", "models", "ocr", "vietocr_vocab.txt"
    )
    spell_onnx: str = os.path.join(
        REPO_ROOT, "assets", "models", "spelling_best_int8.onnx"
    )
    word_vocab_json: str = os.path.join(
        REPO_ROOT, "assets", "models", "word_vocab.json"
    )
    char_vocab_json: str = os.path.join(
        REPO_ROOT, "assets", "models", "char_vocab.json"
    )


@dataclass(frozen=True)
class LineBox:
    left: int
    top: int
    right: int
    bottom: int

    @property
    def width(self) -> int:
        return self.right - self.left

    @property
    def height(self) -> int:
        return self.bottom - self.top

    def clamp_to(self, max_width: int, max_height: int) -> LineBox:
        l = max(0, min(self.left, max_width))
        t = max(0, min(self.top, max_height))
        r = max(l, min(self.right, max_width))
        b = max(t, min(self.bottom, max_height))
        return LineBox(left=l, top=t, right=r, bottom=b)


@dataclass(frozen=True)
class SampleRunResult:
    raw_text: str
    post_spell_text: str | None
    line_texts: list[str]
    boxes: list[LineBox]
    preprocess_ms: float
    det_ms: float
    box_extract_ms: float
    enc_ms: float
    dec_ms: float
    spell_ms: float
    total_ms: float
    line_count: int
    dec_steps: int
    work_size: tuple[int, int]
    det_size: tuple[int, int]


def _box_sum_1d(arr: np.ndarray, r: int, axis: int) -> np.ndarray:
    k = 2 * r + 1
    if axis == 1:
        p = np.pad(arr, ((0, 0), (r, r)), mode="edge")
        cs = np.cumsum(np.pad(p, ((0, 0), (1, 0)), mode="constant"), axis=1)
        return cs[:, k:] - cs[:, :-k]
    p = np.pad(arr, ((r, r), (0, 0)), mode="edge")
    cs = np.cumsum(np.pad(p, ((1, 0), (0, 0)), mode="constant"), axis=0)
    return cs[k:, :] - cs[:-k, :]


def suppress_grid_and_noise(gray: np.ndarray) -> np.ndarray:
    """Mirror HandwritingImagePreprocessor.suppressGridAndNoise in float32."""
    rh, rw = gray.shape
    bg = _box_sum_1d(_box_sum_1d(gray, _BG_RADIUS, 1) / 49.0, _BG_RADIUS, 0) / 49.0
    dark = np.clip(bg - gray, 0.0, None)

    pad_v = np.pad(dark, ((2, 2), (0, 0)), mode="edge")
    d_hmax = np.maximum.reduce([pad_v[i : i + rh, :] for i in range(5)])
    h_mask = (d_hmax > 18.0).astype(np.float32)
    h_cnt = _box_sum_1d(h_mask, _LINE_RADIUS, 1)
    h_sum = _box_sum_1d(d_hmax * h_mask, _LINE_RADIUS, 1)
    h_line = np.where(h_cnt >= 48.0, h_sum / np.maximum(h_cnt, 1.0), 0.0)

    pad_h = np.pad(dark, ((0, 0), (2, 2)), mode="edge")
    d_vmax = np.maximum.reduce([pad_h[:, i : i + rw] for i in range(5)])
    v_mask = (d_vmax > 18.0).astype(np.float32)
    v_cnt = _box_sum_1d(v_mask, _LINE_RADIUS, 0)
    v_sum = _box_sum_1d(d_vmax * v_mask, _LINE_RADIUS, 0)
    v_line = np.where(v_cnt >= 48.0, v_sum / np.maximum(v_cnt, 1.0), 0.0)

    no_grid = np.clip(dark - np.maximum(h_line, v_line) * 1.15, 0.0, None)
    nb_mask = (no_grid > 20.0).astype(np.float32)
    nb_cnt = _box_sum_1d(_box_sum_1d(nb_mask, 1, 1), 1, 0)
    return np.where((nb_cnt >= 5.0) | (no_grid > 130.0), no_grid, 0.0).astype(
        np.float32
    )


def _dart_round(x: float) -> int:
    """Match Dart double.round() (half away from zero)."""
    return int(math.floor(x + 0.5)) if x >= 0.0 else -int(math.floor(-x + 0.5))


_SKEW_MAX_SIDE = 400
_SKEW_BG_RADIUS = 12
_SKEW_MIN_ROTATE_DEG = 0.75
_SKEW_MIN_GAIN = 0.05


def _block_factor(height: int, width: int) -> int:
    return max(1, -(-max(height, width) // _SKEW_MAX_SIDE))


def _block_mean(arr: np.ndarray, factor: int) -> np.ndarray:
    """Mean over factor x factor blocks; partial edge blocks are zero-padded."""
    if factor == 1:
        return arr
    h, w = arr.shape
    ph = -(-h // factor) * factor
    pw = -(-w // factor) * factor
    padded = np.zeros((ph, pw), dtype=np.float64)
    padded[:h, :w] = arr
    return padded.reshape(ph // factor, factor, pw // factor, factor).mean(axis=(1, 3))


def estimate_skew_degrees(dark: np.ndarray, max_deg: float = 8.0, step: float = 0.5) -> float:
    """Angle (degrees) to rotate the page COUNTER-CLOCKWISE, as displayed, to make text horizontal.

    Projection-profile search: for each candidate angle the ink is projected onto the
    rotated vertical axis and the variance of the row histogram is measured. Returns 0.0
    when the best angle does not beat angle 0 by at least 5 percent of variance.
    """
    arr = np.asarray(dark, dtype=np.float64)
    if arr.ndim != 2:
        raise ValueError("dark must be a 2-D array")
    arr = _block_mean(arr, _block_factor(*arr.shape))
    th, tw = arr.shape

    ys, xs = np.nonzero(arr > 0.0)
    if ys.size == 0:
        return 0.0
    ws = arr[ys, xs]
    total = float(ws.sum())
    dx = xs - (tw - 1) / 2.0
    dy = ys - (th - 1) / 2.0

    half = int(math.ceil(math.hypot(th, tw) / 2.0)) + 1
    n_bins = 2 * half + 1

    def variance(deg: float) -> float:
        rad = math.radians(deg)
        yp = -dx * math.sin(rad) + dy * math.cos(rad)
        bins = np.floor(yp + 0.5).astype(np.int64) + half
        hist = np.bincount(bins, weights=ws, minlength=n_bins)
        return float(np.dot(hist, hist)) / n_bins - (total / n_bins) ** 2

    base = variance(0.0)
    if base <= 0.0:
        return 0.0
    n_steps = int(round(max_deg / step))
    best_deg = 0.0
    best_var = base
    for i in range(-n_steps, n_steps + 1):
        deg = i * step
        v = variance(deg)
        if v > best_var:
            best_var = v
            best_deg = deg
    if best_deg == 0.0 or best_var - base < _SKEW_MIN_GAIN * base:
        return 0.0
    return float(best_deg)


def rotate_rgb(image: Image.Image, degrees: float) -> Image.Image:
    """Rotate counter-clockwise by degrees with bicubic resampling; exposed corners are white."""
    return image.rotate(
        degrees,
        resample=Image.Resampling.BICUBIC,
        expand=True,
        fillcolor=(255, 255, 255),
    )


def _skew_dark_from_rgb(rgb: np.ndarray) -> np.ndarray:
    """Background-subtracted darkness of a page, reduced to a <= 400 px block-mean thumbnail."""
    gray = (
        0.299 * rgb[:, :, 0].astype(np.float64)
        + 0.587 * rgb[:, :, 1].astype(np.float64)
        + 0.114 * rgb[:, :, 2].astype(np.float64)
    )
    thumb = _block_mean(gray, _block_factor(*gray.shape))
    k = 2 * _SKEW_BG_RADIUS + 1
    bg = _box_sum_1d(_box_sum_1d(thumb, _SKEW_BG_RADIUS, 1), _SKEW_BG_RADIUS, 0) / (k * k)
    return np.clip(bg - thumb, 0.0, None)


def preprocess_page(image: Image.Image, *, deskew: bool = False) -> dict:
    """Mirror HandwritingImagePreprocessor.preprocess for a PIL Image.

    With deskew=True the oriented page is rotated by the estimated skew before the
    work-size downscale, when |skew| >= 0.75. "skew_degrees" is the angle applied (0.0 if none).
    """
    oriented = ImageOps.exif_transpose(image).convert("RGB")
    skew_applied = 0.0
    if deskew:
        skew = estimate_skew_degrees(_skew_dark_from_rgb(np.asarray(oriented)))
        if abs(skew) >= _SKEW_MIN_ROTATE_DEG:
            oriented = rotate_rgb(oriented, skew)
            skew_applied = skew
    largest = max(oriented.width, oriented.height)
    if largest > _MAX_WORK_SIDE:
        scale = _MAX_WORK_SIDE / largest
        work_w = max(1, _dart_round(oriented.width * scale))
        work_h = max(1, _dart_round(oriented.height * scale))
        work_img = oriented.resize((work_w, work_h), Image.Resampling.BILINEAR)
    else:
        work_img = oriented
        work_w, work_h = work_img.size

    work_rgb = np.asarray(work_img, dtype=np.uint8)
    det_ratio = min(1.0, _MAX_DET_SIDE / max(work_w, work_h))
    det_w = max(32, _dart_round((work_w * det_ratio) / 32.0) * 32)
    det_h = max(32, _dart_round((work_h * det_ratio) / 32.0) * 32)

    if det_w == work_w and det_h == work_h:
        det_img = work_img
    else:
        det_img = work_img.resize((det_w, det_h), Image.Resampling.BILINEAR)

    det_rgb = np.asarray(det_img, dtype=np.float32)
    gray = 0.299 * det_rgb[:, :, 0] + 0.587 * det_rgb[:, :, 1] + 0.114 * det_rgb[:, :, 2]
    clean_dark = suppress_grid_and_noise(gray.astype(np.float32))

    clean_val = np.clip(255.0 - clean_dark, 0.0, 255.0) / 255.0
    det_input = np.stack(
        [
            (clean_val - 0.485) / 0.229,
            (clean_val - 0.456) / 0.224,
            (clean_val - 0.406) / 0.225,
        ],
        axis=0,
    )[None].astype(np.float32)

    return {
        "det_input": det_input,
        "clean_dark": clean_dark,
        "det_width": det_w,
        "det_height": det_h,
        "work_rgb": work_rgb,
        "work_width": work_w,
        "work_height": work_h,
        "skew_degrees": skew_applied,
    }


def _single_line_fallback(
    clean_dark: np.ndarray, work_w: int, work_h: int
) -> list[LineBox]:
    if work_h <= 0 or (work_w / work_h) < 2.2:
        return []
    det_h, det_w = clean_dark.shape
    ys, xs = np.nonzero(clean_dark > 35.0)
    if len(xs) < 40:
        return []
    min_x, max_x = int(xs.min()), int(xs.max())
    min_y, max_y = int(ys.min()), int(ys.max())
    if max_x <= min_x or max_y <= min_y:
        return []
    bw = max_x - min_x + 1
    bh = max_y - min_y + 1
    pad_x = max(6, _dart_round(bw * 0.05))
    pad_y = max(4, _dart_round(bh * 0.12))
    scale_x = work_w / det_w
    scale_y = work_h / det_h
    box = LineBox(
        left=_dart_round((min_x - pad_x) * scale_x),
        top=_dart_round((min_y - pad_y) * scale_y),
        right=_dart_round((max_x + 1 + pad_x) * scale_x),
        bottom=_dart_round((max_y + 1 + pad_y) * scale_y),
    ).clamp_to(work_w, work_h)
    return [box] if (box.width >= 8 and box.height >= 8) else []


def extract_line_boxes(
    prob_map: np.ndarray,
    clean_dark: np.ndarray,
    work_w: int,
    work_h: int,
    max_lines: int = 40,
) -> list[LineBox]:
    """Mirror HandwritingImagePreprocessor.extractLineBoxes."""
    if max_lines <= 0:
        return []
    det_h, det_w = prob_map.shape
    if clean_dark.shape != (det_h, det_w):
        return []

    visited = np.zeros((det_h, det_w), dtype=np.uint8)
    raw_boxes: list[tuple[float, float, float, float]] = []

    ys_cand, xs_cand = np.nonzero(prob_map > 0.3)
    for sy, sx in zip(ys_cand.tolist(), xs_cand.tolist()):
        if visited[sy, sx]:
            continue
        queue = deque([(sy, sx)])
        visited[sy, sx] = 1
        min_x = max_x = sx
        min_y = max_y = sy
        area = 0
        score_sum = 0.0

        while queue:
            cy, cx = queue.popleft()
            area += 1
            score_sum += float(prob_map[cy, cx])
            if cx < min_x:
                min_x = cx
            if cx > max_x:
                max_x = cx
            if cy < min_y:
                min_y = cy
            if cy > max_y:
                max_y = cy

            if cy > 0 and not visited[cy - 1, cx] and prob_map[cy - 1, cx] > 0.3:
                visited[cy - 1, cx] = 1
                queue.append((cy - 1, cx))
            if (
                cy + 1 < det_h
                and not visited[cy + 1, cx]
                and prob_map[cy + 1, cx] > 0.3
            ):
                visited[cy + 1, cx] = 1
                queue.append((cy + 1, cx))
            if cx > 0 and not visited[cy, cx - 1] and prob_map[cy, cx - 1] > 0.3:
                visited[cy, cx - 1] = 1
                queue.append((cy, cx - 1))
            if (
                cx + 1 < det_w
                and not visited[cy, cx + 1]
                and prob_map[cy, cx + 1] > 0.3
            ):
                visited[cy, cx + 1] = 1
                queue.append((cy, cx + 1))

        mean_score = score_sum / area
        bw = max_x - min_x + 1
        bh = max_y - min_y + 1
        if mean_score < 0.5 or min(bw, bh) < 4 or area < 20:
            continue

        d = (bw * bh) * 1.7 / (2.0 * (bw + bh))
        raw_boxes.append(
            (
                max(0.0, min_x - d),
                max(0.0, min_y - d * 1.25),
                min(float(det_w), max_x + 1 + d),
                min(float(det_h), max_y + 1 + d * 1.25),
            )
        )

    if not raw_boxes:
        return _single_line_fallback(clean_dark, work_w, work_h)

    raw_boxes.sort(key=lambda b: ((b[1] + b[3]) * 0.5, b[0]))

    merged: list[list[float]] = []
    for box in raw_boxes:
        placed = False
        for m in merged:
            overlap_y = min(box[3], m[3]) - max(box[1], m[1])
            min_h = min(box[3] - box[1], m[3] - m[1])
            if min_h > 0 and overlap_y >= min_h * 0.35:
                m[0] = min(m[0], box[0])
                m[1] = min(m[1], box[1])
                m[2] = max(m[2], box[2])
                m[3] = max(m[3], box[3])
                placed = True
                break
        if not placed:
            merged.append([box[0], box[1], box[2], box[3]])

    merged.sort(key=lambda b: b[1])

    scale_x = work_w / det_w
    scale_y = work_h / det_h
    dark_mask = clean_dark > 35.0
    final_boxes: list[LineBox] = []

    for x0, y0, x1, y1 in merged:
        lh = max(12.0, y1 - y0)
        cy0 = max(0, _dart_round(y0 - lh * 0.40))
        cy1 = min(det_h, _dart_round(y1 + lh * 0.40))

        col_ink = dark_mask[cy0:cy1, :].sum(axis=0)
        max_gap = max(20, _dart_round(lh * 1.8))

        nx0 = max(0, min(_dart_round(x0), det_w))
        gap = 0
        for x in range(nx0 - 1, -1, -1):
            if col_ink[x] >= 3:
                nx0 = x
                gap = 0
            else:
                gap += 1
                if gap > max_gap:
                    break

        nx1 = max(0, min(_dart_round(x1), det_w))
        gap = 0
        for x in range(nx1, det_w):
            if col_ink[x] >= 3:
                nx1 = x + 1
                gap = 0
            else:
                gap += 1
                if gap > max_gap:
                    break

        row_counts = dark_mask[cy0:cy1, nx0:nx1].sum(axis=1)
        active_rows = np.nonzero(row_counts >= 2)[0]
        if len(active_rows) > 0:
            ty0 = cy0 + int(active_rows[0])
            ty1 = cy0 + int(active_rows[-1]) + 1
            tlh = max(12, ty1 - ty0)
            v_pad = max(4, _dart_round(tlh * 0.14))
            cy0 = max(0, ty0 - v_pad)
            cy1 = min(det_h, ty1 + v_pad)

        h_pad = max(6, _dart_round(lh * 0.25))
        nx0 = max(0, nx0 - h_pad)
        nx1 = min(det_w, nx1 + h_pad)

        box = LineBox(
            left=_dart_round(nx0 * scale_x),
            top=_dart_round(cy0 * scale_y),
            right=_dart_round(nx1 * scale_x),
            bottom=_dart_round(cy1 * scale_y),
        ).clamp_to(work_w, work_h)

        if box.width >= 8 and box.height >= 8:
            final_boxes.append(box)

    return _suppress_contained_boxes(final_boxes, max_lines)


def _suppress_contained_boxes(
    boxes: list[LineBox], max_lines: int
) -> list[LineBox]:
    if not boxes or max_lines <= 0:
        return []
    by_area_desc = sorted(boxes, key=lambda b: b.width * b.height, reverse=True)
    kept: list[LineBox] = []
    for candidate in by_area_desc:
        cand_area = candidate.width * candidate.height
        contained = False
        for parent in kept:
            inter_w = max(
                0, min(parent.right, candidate.right) - max(parent.left, candidate.left)
            )
            inter_h = max(
                0, min(parent.bottom, candidate.bottom) - max(parent.top, candidate.top)
            )
            if inter_w * inter_h >= 0.70 * cand_area:
                contained = True
                break
        if not contained:
            kept.append(candidate)
    kept.sort(key=lambda b: (b.top, b.left))
    return kept[:max_lines]


_INK_THRESHOLD = 35.0
_MIN_PIECE_ASPECT = 2


def split_wide_boxes(
    boxes: list[LineBox],
    *,
    clean_dark: np.ndarray,
    det_w: int,
    det_h: int,
    work_w: int,
    work_h: int,
    max_aspect: int,
) -> list[LineBox]:
    """Mirror HandwritingImagePreprocessor.splitWideBoxes.

    A box with width > max_aspect * height is cut at a blank column (no ink in
    the box's full height) inside a blank run of at least 0.6 * height columns,
    nearest to the ideal equal division point. Pieces keep the box's top and
    bottom. Each piece is at least 2 x height wide, so tiny pieces (dots,
    single strokes) are never produced. Boxes that cannot be cut are kept
    whole. max_aspect <= 0 is off.
    """
    if max_aspect <= 0:
        return list(boxes)
    out: list[LineBox] = []
    for box in boxes:
        if box.width <= max_aspect * box.height:
            out.append(box)
            continue
        r0 = box.top * det_h // work_h
        r1 = min(det_h, max(r0 + 1, -((-box.bottom * det_h) // work_h)))
        col_ink = (clean_dark[r0:r1, :] > _INK_THRESHOLD).any(axis=0)

        def blank(x: int) -> bool:
            return not bool(col_ink[min(det_w - 1, x * det_w // work_w)])

        out.extend(_split_box_at_gaps(box, blank, max_aspect))
    return out


def _split_box_at_gaps(box: LineBox, blank, max_aspect: int) -> list[LineBox]:
    h = box.height
    w = box.width
    if h <= 0 or w <= max_aspect * h:
        return [box]
    n = -((-w) // (max_aspect * h))
    ideal = box.left + w // n
    lo = box.left + 1
    hi = box.right - 1
    min_piece = _MIN_PIECE_ASPECT * h
    cut_lo = box.left + min_piece
    cut_hi = box.right - min_piece
    best_cut: int | None = None
    best_dist = 0
    run_start: int | None = None
    for x in range(lo, hi + 2):
        is_blank = x <= hi and blank(x)
        if is_blank and run_start is None:
            run_start = x
        elif not is_blank and run_start is not None:
            run_end = x - 1
            a = max(run_start, cut_lo)
            b = min(run_end, cut_hi)
            if (run_end - run_start + 1) * 5 >= 3 * h and a <= b:
                cut = min(max(ideal, a), b)
                dist = abs(cut - ideal)
                if best_cut is None or dist < best_dist:
                    best_cut, best_dist = cut, dist
            run_start = None
    if best_cut is None:
        return [box]
    left_piece = LineBox(box.left, box.top, best_cut, box.bottom)
    right_piece = LineBox(best_cut, box.top, box.right, box.bottom)
    return _split_box_at_gaps(left_piece, blank, max_aspect) + _split_box_at_gaps(
        right_piece, blank, max_aspect
    )


def prepare_line_tensor(
    work_rgb: np.ndarray, box: LineBox
) -> tuple[np.ndarray, int]:
    """Mirror HandwritingImagePreprocessor.prepareLineTensor."""
    work_h, work_w, _ = work_rgb.shape
    clamped = box.clamp_to(work_w, work_h)
    crop_w = max(1, clamped.width)
    crop_h = max(1, clamped.height)
    crop_arr = work_rgb[clamped.top : clamped.top + crop_h, clamped.left : clamped.left + crop_w]
    crop_img = Image.fromarray(crop_arr, mode="RGB")

    target_w = max(32, min(1024, _dart_round(32.0 * crop_w / crop_h)))
    resized = crop_img.resize((target_w, 32), Image.Resampling.BICUBIC)
    arr = np.asarray(resized, dtype=np.float32) / 255.0
    tensor = arr.transpose(2, 0, 1)[None].astype(np.float32)
    return tensor, target_w


def _normalize_spell_token(token: str) -> str:
    norm = unicodedata.normalize("NFC", token).lower()
    for old_form, new_form in _TONE_NORM:
        norm = norm.replace(old_form, new_form)
    return norm


def _preserve_case(original: str, replacement: str) -> str:
    if not original or not replacement:
        return replacement
    if original.lower() == replacement:
        return original
    if original == original.upper() and original != original.lower():
        return replacement.upper()
    if original[0] == original[0].upper() and original[0] != original[0].lower():
        return replacement[0].upper() + replacement[1:]
    return replacement


def _draw_overlay(
    work_rgb: np.ndarray,
    boxes: list[LineBox],
    line_texts: list[str],
    overlay_path: str,
) -> None:
    os.makedirs(os.path.dirname(os.path.abspath(overlay_path)), exist_ok=True)
    im = Image.fromarray(work_rgb, mode="RGB")
    draw = ImageDraw.Draw(im)
    try:
        font = ImageFont.truetype(r"C:\Windows\Fonts\arial.ttf", 14)
    except OSError:
        font = ImageFont.load_default()
    for idx, box in enumerate(boxes):
        draw.rectangle(
            [(box.left, box.top), (box.right, box.bottom)],
            outline=(0, 180, 0),
            width=2,
        )
        label = f"#{idx + 1}: {line_texts[idx]}" if idx < len(line_texts) else f"#{idx + 1}"
        text_y = max(0, box.top - 16)
        draw.text((box.left, text_y), label, fill=(200, 0, 0), font=font)
    im.save(overlay_path)


class OcrBenchmarkRunner:
    """Offline DBNet + VietOCR ONNX (+ optional spelling) runner with stage timings."""

    def __init__(
        self,
        paths: OcrModelPaths | None = None,
        *,
        enable_spelling: bool = False,
        intra_op_threads: int = 2,
        max_decode_steps: int = 128,
        spell_threshold: float = 0.55,
        spell_passes: int = 2,
        max_line_aspect: int = 0,
        deskew: bool = False,
        beam_width: int = 1,
        ban_special: bool = False,
    ) -> None:
        self.paths = paths or OcrModelPaths()
        self.max_decode_steps = max_decode_steps
        self.beam_width = beam_width
        self.ban_special = ban_special
        self.max_line_aspect = max_line_aspect
        self.deskew = deskew
        self.spell_threshold = spell_threshold
        self.spell_passes = spell_passes
        self.session_init_ms: dict[str, float] = {}

        opts = ort.SessionOptions()
        opts.intra_op_num_threads = intra_op_threads
        opts.inter_op_num_threads = 1

        with open(self.paths.vocab_txt, encoding="utf-8") as f:
            self.vocab = f.read().replace("\r\n", "\n").split("\n")
            while self.vocab and self.vocab[-1] == "":
                self.vocab.pop()
        if (
            len(self.vocab) != 233
            or self.vocab[_PAD_ID] != "<pad>"
            or self.vocab[_SOS_ID] != "<sos>"
            or self.vocab[_EOS_ID] != "<eos>"
            or self.vocab[232] != " "
        ):
            raise ValueError(
                f"Invalid VietOCR vocab at {self.paths.vocab_txt}: "
                f"len={len(self.vocab)}, expected 233"
            )

        t0 = time.perf_counter()
        self.det_session = ort.InferenceSession(
            self.paths.det_onnx, sess_options=opts, providers=["CPUExecutionProvider"]
        )
        self.session_init_ms["det"] = (time.perf_counter() - t0) * 1000.0

        t0 = time.perf_counter()
        self.enc_session = ort.InferenceSession(
            self.paths.enc_onnx, sess_options=opts, providers=["CPUExecutionProvider"]
        )
        self.session_init_ms["enc"] = (time.perf_counter() - t0) * 1000.0

        t0 = time.perf_counter()
        self.dec_session = ort.InferenceSession(
            self.paths.dec_onnx, sess_options=opts, providers=["CPUExecutionProvider"]
        )
        self.session_init_ms["dec"] = (time.perf_counter() - t0) * 1000.0

        self.spell_session: ort.InferenceSession | None = None
        self.word_list: list[str] = []
        self.word_to_id: dict[str, int] = {}
        self.char_to_id: dict[str, int] = {}

        if enable_spelling:
            t0 = time.perf_counter()
            self.spell_session = ort.InferenceSession(
                self.paths.spell_onnx,
                sess_options=opts,
                providers=["CPUExecutionProvider"],
            )
            with open(self.paths.word_vocab_json, encoding="utf-8") as f:
                self.word_list = json.load(f)
            with open(self.paths.char_vocab_json, encoding="utf-8") as f:
                char_list = json.load(f)
            self.word_to_id = {w: i for i, w in enumerate(self.word_list)}
            self.char_to_id = {c: i for i, c in enumerate(char_list)}
            self.session_init_ms["spell"] = (time.perf_counter() - t0) * 1000.0

    def warmup(self, runs: int = 1) -> float:
        t0 = time.perf_counter()
        det_name = self.det_session.get_inputs()[0].name
        enc_name = self.enc_session.get_inputs()[0].name
        dec_inputs = self.dec_session.get_inputs()
        dec_tok = dec_inputs[0].name
        dec_mem = dec_inputs[1].name

        dummy_det = np.zeros((1, 3, 64, 64), dtype=np.float32)
        dummy_line = np.zeros((1, 3, 32, 64), dtype=np.float32)
        dummy_tok = np.array([[_SOS_ID]], dtype=np.int64)

        for _ in range(max(1, runs)):
            self.det_session.run(None, {det_name: dummy_det})
            mem = self.enc_session.run(None, {enc_name: dummy_line})[0]
            self.dec_session.run(None, {dec_tok: dummy_tok, dec_mem: mem})
            if self.spell_session is not None:
                self.spell_session.run(
                    None,
                    {
                        "word_ids": np.array([[1]], dtype=np.int64),
                        "char_ids": np.array([[[1]]], dtype=np.int64),
                    },
                )
        return (time.perf_counter() - t0) * 1000.0

    def _recognize_line(self, line_tensor: np.ndarray) -> tuple[str, int, float, float]:
        if self.beam_width > 1:
            return self._recognize_line_beam(line_tensor)
        enc_name = self.enc_session.get_inputs()[0].name
        dec_inputs = self.dec_session.get_inputs()
        dec_tok_name = dec_inputs[0].name
        dec_mem_name = dec_inputs[1].name

        t_enc = time.perf_counter()
        memory = self.enc_session.run(None, {enc_name: line_tensor})[0]
        enc_ms = (time.perf_counter() - t_enc) * 1000.0

        ids = [_SOS_ID]
        steps = 0
        t_dec = time.perf_counter()
        vocab_size = len(self.vocab)
        for _ in range(self.max_decode_steps):
            steps += 1
            tok = np.asarray(ids, dtype=np.int64).reshape(len(ids), 1)
            logits = self.dec_session.run(
                None, {dec_tok_name: tok, dec_mem_name: memory}
            )[0]
            last_logits = logits.reshape(-1, vocab_size)[-1]
            if self.ban_special:
                last_logits = last_logits.copy()
                last_logits[[_PAD_ID, _SOS_ID, _MASK_ID]] = -np.inf
            best_id = int(np.argmax(last_logits))
            if best_id == _EOS_ID:
                break
            ids.append(best_id)
        dec_ms = (time.perf_counter() - t_dec) * 1000.0

        return decode_token_ids(ids, self.vocab), steps, enc_ms, dec_ms

    def _recognize_line_beam(self, line_tensor: np.ndarray) -> tuple[str, int, float, float]:
        enc_name = self.enc_session.get_inputs()[0].name
        dec_inputs = self.dec_session.get_inputs()
        dec_tok_name = dec_inputs[0].name
        dec_mem_name = dec_inputs[1].name

        t_enc = time.perf_counter()
        memory = self.enc_session.run(None, {enc_name: line_tensor})[0]
        enc_ms = (time.perf_counter() - t_enc) * 1000.0

        vocab_size = len(self.vocab)
        calls = 0

        def score_fn(prefix: list[int]) -> np.ndarray:
            nonlocal calls
            calls += 1
            tok = np.asarray(prefix, dtype=np.int64).reshape(len(prefix), 1)
            logits = self.dec_session.run(
                None, {dec_tok_name: tok, dec_mem_name: memory}
            )[0]
            last = logits.reshape(-1, vocab_size)[-1].astype(np.float64)
            shifted = last - last.max()
            logp = shifted - math.log(float(np.exp(shifted).sum()))
            return logp.astype(np.float32)

        t_dec = time.perf_counter()
        ids = beam_search_decode(
            score_fn,
            beam_width=self.beam_width,
            max_steps=self.max_decode_steps,
            sos_id=_SOS_ID,
            eos_id=_EOS_ID,
        )
        dec_ms = (time.perf_counter() - t_dec) * 1000.0

        return decode_token_ids(ids, self.vocab), calls, enc_ms, dec_ms

    def _recognize_box(
        self, page: dict, box: LineBox
    ) -> tuple[str, int, float, float]:
        if self.max_line_aspect > 0:
            pieces = split_wide_boxes(
                [box],
                clean_dark=page["clean_dark"],
                det_w=page["det_width"],
                det_h=page["det_height"],
                work_w=page["work_width"],
                work_h=page["work_height"],
                max_aspect=self.max_line_aspect,
            )
        else:
            pieces = [box]

        texts: list[str] = []
        steps_total = 0
        enc_ms_total = 0.0
        dec_ms_total = 0.0
        for piece in pieces:
            line_tensor, _ = prepare_line_tensor(page["work_rgb"], piece)
            text, steps, enc_ms, dec_ms = self._recognize_line(line_tensor)
            steps_total += steps
            enc_ms_total += enc_ms
            dec_ms_total += dec_ms
            cleaned = text.strip()
            if cleaned:
                texts.append(cleaned)
        return " ".join(texts), steps_total, enc_ms_total, dec_ms_total

    def _correct_text(self, text: str) -> str:
        if self.spell_session is None or not text.strip():
            return text
        out_lines: list[str] = []
        for line in text.split("\n"):
            if not line.strip():
                out_lines.append(line)
                continue
            spans: list[tuple[int, int, str, str]] = []
            for m in re.finditer(r"\S+", line):
                run = m.group(0)
                run_base = m.start()
                cursor = 0
                for pm in _PUNCT_RE.finditer(run):
                    if pm.start() > cursor:
                        raw = run[cursor : pm.start()]
                        spans.append(
                            (run_base + cursor, run_base + pm.start(), raw, _normalize_spell_token(raw))
                        )
                    p = pm.group(0)
                    spans.append(
                        (run_base + pm.start(), run_base + pm.end(), p, _normalize_spell_token(p))
                    )
                    cursor = pm.end()
                if cursor < len(run):
                    raw = run[cursor:]
                    spans.append(
                        (run_base + cursor, run_base + len(run), raw, _normalize_spell_token(raw))
                    )
            if not spans:
                out_lines.append(line)
                continue

            edits: dict[int, str] = {}
            chunk_start = 0
            while chunk_start < len(spans):
                remaining = len(spans) - chunk_start
                if remaining <= 192:
                    chunk_end = len(spans)
                else:
                    chunk_end = chunk_start + 192
                    for idx in range(chunk_end - 1, max(chunk_start + 1, chunk_end - 32) - 1, -1):
                        if spans[idx][3] in _SENTENCE_SPLITTERS:
                            chunk_end = idx + 1
                            break

                orig_tokens = [spans[i][3] for i in range(chunk_start, chunk_end)]
                cur_tokens = list(orig_tokens)
                for _ in range(self.spell_passes):
                    w_count = len(cur_tokens)
                    max_c = max(1, max(len(t[:24]) for t in cur_tokens))
                    w_ids = np.array(
                        [[self.word_to_id.get(t, 1) for t in cur_tokens]], dtype=np.int64
                    )
                    c_ids = np.zeros((1, w_count, max_c), dtype=np.int64)
                    for ti, tok in enumerate(cur_tokens):
                        for ci, ch in enumerate(tok[:24]):
                            c_ids[0, ti, ci] = self.char_to_id.get(ch, 1)
                    err_probs, corr_ids = self.spell_session.run(
                        None, {"word_ids": w_ids, "char_ids": c_ids}
                    )
                    dirty = False
                    for ti in range(w_count):
                        if float(err_probs[0, ti]) < self.spell_threshold:
                            continue
                        cid = int(corr_ids[0, ti])
                        if cid in (0, 1) or cid >= len(self.word_list):
                            continue
                        cand = self.word_list[cid]
                        if cand != cur_tokens[ti]:
                            cur_tokens[ti] = cand
                            dirty = True
                    if not dirty:
                        break
                for offset, (orig_tok, new_tok) in enumerate(zip(orig_tokens, cur_tokens)):
                    if new_tok != orig_tok:
                        edits[chunk_start + offset] = new_tok
                chunk_start = chunk_end

            if not edits:
                out_lines.append(line)
                continue

            rebuilt: list[str] = []
            cursor = 0
            for idx, (s, e, raw, _) in enumerate(spans):
                rebuilt.append(line[cursor:s])
                if idx in edits:
                    rebuilt.append(_preserve_case(raw, edits[idx]))
                else:
                    rebuilt.append(raw)
                cursor = e
            rebuilt.append(line[cursor:])
            out_lines.append("".join(rebuilt))
        return "\n".join(out_lines)

    def run_image(
        self,
        image_path: str,
        *,
        with_spelling: bool = False,
        overlay_path: str | None = None,
    ) -> SampleRunResult:
        t_total = time.perf_counter()

        t0 = time.perf_counter()
        with Image.open(image_path) as im:
            page = preprocess_page(im, deskew=self.deskew)
        preprocess_ms = (time.perf_counter() - t0) * 1000.0

        det_name = self.det_session.get_inputs()[0].name
        t0 = time.perf_counter()
        prob_map = self.det_session.run(None, {det_name: page["det_input"]})[0][0, 0]
        det_ms = (time.perf_counter() - t0) * 1000.0

        t0 = time.perf_counter()
        boxes = extract_line_boxes(
            prob_map=prob_map,
            clean_dark=page["clean_dark"],
            work_w=page["work_width"],
            work_h=page["work_height"],
        )
        box_extract_ms = (time.perf_counter() - t0) * 1000.0

        line_texts: list[str] = []
        enc_ms_total = 0.0
        dec_ms_total = 0.0
        dec_steps_total = 0
        for box in boxes:
            text, steps, enc_ms, dec_ms = self._recognize_box(page, box)
            enc_ms_total += enc_ms
            dec_ms_total += dec_ms
            dec_steps_total += steps
            if text:
                line_texts.append(text)

        raw_text = "\n".join(line_texts)

        spell_ms = 0.0
        post_spell_text: str | None = None
        if with_spelling and self.spell_session is not None:
            t0 = time.perf_counter()
            post_spell_text = self._correct_text(raw_text)
            spell_ms = (time.perf_counter() - t0) * 1000.0

        total_ms = (time.perf_counter() - t_total) * 1000.0

        if overlay_path is not None:
            _draw_overlay(page["work_rgb"], boxes, line_texts, overlay_path)

        return SampleRunResult(
            raw_text=raw_text,
            post_spell_text=post_spell_text,
            line_texts=line_texts,
            boxes=boxes,
            preprocess_ms=preprocess_ms,
            det_ms=det_ms,
            box_extract_ms=box_extract_ms,
            enc_ms=enc_ms_total,
            dec_ms=dec_ms_total,
            spell_ms=spell_ms,
            total_ms=total_ms,
            line_count=len(boxes),
            dec_steps=dec_steps_total,
            work_size=(page["work_width"], page["work_height"]),
            det_size=(page["det_width"], page["det_height"]),
        )
