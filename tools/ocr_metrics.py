"""Vietnamese OCR accuracy metrics (NFC/tone normalization, CER, WER, summaries)."""

from __future__ import annotations

import re
import statistics
import unicodedata
from typing import Sequence

_OLD_TO_NEW_TONES: tuple[tuple[str, str], ...] = (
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
    ("ÒA", "OÀ"),
    ("ÓA", "OÁ"),
    ("ỎA", "OẢ"),
    ("ÕA", "OÃ"),
    ("ỌA", "OẠ"),
    ("ÒE", "OÈ"),
    ("ÓE", "OÉ"),
    ("ỎE", "OẺ"),
    ("ÕE", "OẼ"),
    ("ỌE", "OẸ"),
    ("ÙY", "UỲ"),
    ("ÚY", "UÝ"),
    ("ỦY", "UỶ"),
    ("ŨY", "UỸ"),
    ("ỤY", "UỴ"),
    ("Òa", "Oà"),
    ("Óa", "Oá"),
    ("Ỏa", "Oả"),
    ("Õa", "Oã"),
    ("Ọa", "Oạ"),
    ("Òe", "Oè"),
    ("Óe", "Oé"),
    ("Ỏe", "Oẻ"),
    ("Õe", "Oẽ"),
    ("Ọe", "Oẹ"),
    ("Ùy", "Uỳ"),
    ("Úy", "Uý"),
    ("Ủy", "Uỷ"),
    ("Ũy", "Uỹ"),
    ("Ụy", "Uỵ"),
)

_WS_IN_LINE = re.compile(r"[ \t]+")


def normalize_vi_text(text: str, *, lowercase: bool = False) -> str:
    """Normalize Vietnamese text to NFC, modern tone placement, and clean whitespace."""
    normalized = unicodedata.normalize("NFC", text)
    for old_form, new_form in _OLD_TO_NEW_TONES:
        normalized = normalized.replace(old_form, new_form)
    normalized = normalized.replace("\r\n", "\n").replace("\r", "\n")
    lines = [_WS_IN_LINE.sub(" ", line).strip() for line in normalized.split("\n")]
    cleaned = "\n".join(line for line in lines if line)
    return cleaned.lower() if lowercase else cleaned


def edit_distance(ref: Sequence[str], hyp: Sequence[str]) -> int:
    """Compute Levenshtein edit distance in O(min(len(ref), len(hyp))) space."""
    if len(ref) < len(hyp):
        ref, hyp = hyp, ref
    if not hyp:
        return len(ref)

    prev = list(range(len(hyp) + 1))
    for i, r_item in enumerate(ref, start=1):
        curr = [i]
        for j, h_item in enumerate(hyp, start=1):
            cost = 0 if r_item == h_item else 1
            curr.append(
                min(
                    curr[j - 1] + 1,
                    prev[j] + 1,
                    prev[j - 1] + cost,
                )
            )
        prev = curr
    return prev[-1]


def compute_cer(
    ref: str,
    hyp: str,
    *,
    lowercase: bool = False,
) -> tuple[float, int, int]:
    """Return (cer, char_edits, ref_char_len) after Vietnamese normalization."""
    ref_norm = normalize_vi_text(ref, lowercase=lowercase)
    hyp_norm = normalize_vi_text(hyp, lowercase=lowercase)
    ref_chars = list(ref_norm)
    hyp_chars = list(hyp_norm)
    edits = edit_distance(ref_chars, hyp_chars)
    ref_len = len(ref_chars)
    if ref_len == 0:
        return (0.0 if len(hyp_chars) == 0 else 1.0, edits, 0)
    return (edits / ref_len, edits, ref_len)


def compute_wer(
    ref: str,
    hyp: str,
    *,
    lowercase: bool = False,
) -> tuple[float, int, int]:
    """Return (wer, word_edits, ref_word_len) after Vietnamese normalization."""
    ref_norm = normalize_vi_text(ref, lowercase=lowercase)
    hyp_norm = normalize_vi_text(hyp, lowercase=lowercase)
    ref_words = ref_norm.split()
    hyp_words = hyp_norm.split()
    edits = edit_distance(ref_words, hyp_words)
    ref_len = len(ref_words)
    if ref_len == 0:
        return (0.0 if len(hyp_words) == 0 else 1.0, edits, 0)
    return (edits / ref_len, edits, ref_len)


def _percentile(values: list[float], pct: float) -> float:
    if not values:
        return 0.0
    sorted_vals = sorted(values)
    if len(sorted_vals) == 1:
        return sorted_vals[0]
    rank = (pct / 100.0) * (len(sorted_vals) - 1)
    lo = int(rank)
    hi = min(lo + 1, len(sorted_vals) - 1)
    frac = rank - lo
    return sorted_vals[lo] * (1.0 - frac) + sorted_vals[hi] * frac


def _aggregate_group(records: list[dict]) -> dict:
    ok = [r for r in records if r.get("status") == "ok"]
    err_count = sum(1 for r in records if r.get("status") != "ok")
    if not ok:
        return {
            "ok_count": 0,
            "error_count": err_count,
            "micro_cer": 0.0,
            "macro_cer": 0.0,
            "micro_wer": 0.0,
            "exact_match_rate": 0.0,
            "latency_ms": {"mean": 0.0, "median": 0.0, "p95": 0.0},
            "ms_per_line": 0.0,
            "ms_per_decode_step": 0.0,
            "stages_mean_ms": {},
        }

    total_char_edits = sum(int(r.get("raw_char_edits", 0)) for r in ok)
    total_ref_chars = sum(int(r.get("ref_chars", 0)) for r in ok)
    total_word_edits = sum(int(r.get("raw_word_edits", 0)) for r in ok)
    total_ref_words = sum(int(r.get("ref_words", 0)) for r in ok)

    micro_cer = total_char_edits / total_ref_chars if total_ref_chars > 0 else 0.0
    micro_wer = total_word_edits / total_ref_words if total_ref_words > 0 else 0.0
    macro_cer = statistics.fmean(float(r.get("raw_cer", 0.0)) for r in ok)
    exact_match_rate = sum(1 for r in ok if r.get("exact_match")) / len(ok)

    latencies = [float(r.get("total_ms", 0.0)) for r in ok]
    total_lines = sum(int(r.get("line_count", 0)) for r in ok)
    total_steps = sum(int(r.get("dec_steps", 0)) for r in ok)
    total_ms_sum = sum(latencies)
    dec_ms_sum = sum(float(r.get("dec_ms", 0.0)) for r in ok)

    stages_mean_ms = {
        key: round(statistics.fmean(float(r.get(key, 0.0)) for r in ok), 3)
        for key in (
            "preprocess_ms",
            "det_ms",
            "box_extract_ms",
            "enc_ms",
            "dec_ms",
            "spell_ms",
        )
    }

    group: dict = {
        "ok_count": len(ok),
        "error_count": err_count,
        "micro_cer": micro_cer,
        "macro_cer": macro_cer,
        "micro_wer": micro_wer,
        "exact_match_rate": exact_match_rate,
        "latency_ms": {
            "mean": statistics.fmean(latencies),
            "median": statistics.median(latencies),
            "p95": _percentile(latencies, 95.0),
        },
        "ms_per_line": total_ms_sum / total_lines if total_lines > 0 else 0.0,
        "ms_per_decode_step": dec_ms_sum / total_steps if total_steps > 0 else 0.0,
        "stages_mean_ms": stages_mean_ms,
    }

    if any("spell_char_edits" in r for r in ok):
        spell_char_edits = sum(
            int(r.get("spell_char_edits", r.get("raw_char_edits", 0))) for r in ok
        )
        spell_word_edits = sum(
            int(r.get("spell_word_edits", r.get("raw_word_edits", 0))) for r in ok
        )
        post_cer = spell_char_edits / total_ref_chars if total_ref_chars > 0 else 0.0
        post_wer = spell_word_edits / total_ref_words if total_ref_words > 0 else 0.0
        group["post_spell_micro_cer"] = post_cer
        group["post_spell_micro_wer"] = post_wer
        group["cer_delta"] = post_cer - micro_cer

    mlkit_recs = [r for r in ok if "mlkit_char_edits" in r]
    if mlkit_recs:
        m_edits = sum(int(r["mlkit_char_edits"]) for r in mlkit_recs)
        m_chars = sum(int(r.get("ref_chars", 0)) for r in mlkit_recs)
        group["mlkit_micro_cer"] = m_edits / m_chars if m_chars > 0 else 0.0

    return group


def summarize_records(records: list[dict]) -> dict:
    """Summarize benchmark records overall and grouped by capture condition."""
    by_cond_map: dict[str, list[dict]] = {}
    for rec in records:
        cond = str(rec.get("condition") or "unspecified")
        by_cond_map.setdefault(cond, []).append(rec)

    return {
        "overall": _aggregate_group(records),
        "by_condition": {
            cond: _aggregate_group(group_recs)
            for cond, group_recs in sorted(by_cond_map.items())
        },
    }
