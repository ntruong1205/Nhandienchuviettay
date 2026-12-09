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

# Per-character Vietnamese metrics ---------------------------------------------

# 12 nguyên âm (a ă â e ê i o ô ơ u ư y) ở dạng tổ hợp NFD; NFC được tạo bằng unicodedata.
_VOWEL_BASES_NFD: tuple[str, ...] = (
    "a",
    "ă",
    "â",
    "e",
    "ê",
    "i",
    "o",
    "ô",
    "ơ",
    "u",
    "ư",
    "y",
)
# 17 phụ âm, gồm đ (không phân rã được nên dùng ký tự U+0111).
_CONSONANTS: tuple[str, ...] = (
    "b",
    "c",
    "d",
    "đ",
    "g",
    "h",
    "k",
    "l",
    "m",
    "n",
    "p",
    "q",
    "r",
    "s",
    "t",
    "v",
    "x",
)
# Không dấu, sắc, huyền, hỏi, ngã, nặng.
_TONE_MARKS: tuple[str, ...] = ("", "́", "̀", "̉", "̃", "̣")
_TONE_COMBINING: frozenset[str] = frozenset(_TONE_MARKS[1:])
_BASE_OVERRIDES: dict[str, str] = {"đ": "d", "Đ": "D"}


def _build_vietnamese_letters() -> str:
    lower = [
        unicodedata.normalize("NFC", base + tone)
        for base in _VOWEL_BASES_NFD
        for tone in _TONE_MARKS
    ]
    lower.extend(unicodedata.normalize("NFC", cons) for cons in _CONSONANTS)
    upper = [unicodedata.normalize("NFC", ch.upper()) for ch in lower]
    return "".join(lower + upper)


VIETNAMESE_LETTERS: str = _build_vietnamese_letters()


def strip_tone(ch: str) -> str:
    """Remove the five Vietnamese tone marks, keeping hat, breve, horn and stroke."""
    decomposed = unicodedata.normalize("NFD", ch)
    kept = "".join(c for c in decomposed if c not in _TONE_COMBINING)
    return unicodedata.normalize("NFC", kept)


def _base_letter(ch: str) -> str:
    decomposed = unicodedata.normalize("NFD", ch)
    base = "".join(c for c in decomposed if not unicodedata.combining(c))
    return _BASE_OVERRIDES.get(base, base)


def _is_diacritic_letter(ch: str) -> bool:
    return not ch.isascii() and ch.isalpha()


def _align_chars(ref: str, hyp: str) -> list[tuple[str | None, str | None]]:
    """Levenshtein alignment on characters; None marks a deletion or insertion gap."""
    n, m = len(ref), len(hyp)
    dp = [[0] * (m + 1) for _ in range(n + 1)]
    for i in range(n + 1):
        dp[i][0] = i
    for j in range(m + 1):
        dp[0][j] = j
    for i in range(1, n + 1):
        for j in range(1, m + 1):
            cost = 0 if ref[i - 1] == hyp[j - 1] else 1
            dp[i][j] = min(dp[i - 1][j - 1] + cost, dp[i - 1][j] + 1, dp[i][j - 1] + 1)

    ops: list[tuple[str | None, str | None]] = []
    i, j = n, m
    while i > 0 or j > 0:
        if i > 0 and j > 0 and dp[i][j] == dp[i - 1][j - 1] + (
            0 if ref[i - 1] == hyp[j - 1] else 1
        ):
            ops.append((ref[i - 1], hyp[j - 1]))
            i -= 1
            j -= 1
        elif i > 0 and dp[i][j] == dp[i - 1][j] + 1:
            ops.append((ref[i - 1], None))
            i -= 1
        else:
            ops.append((None, hyp[j - 1]))
            j -= 1
    ops.reverse()
    return ops


def vietnamese_char_report(
    pairs: Sequence[tuple[str, str]],
    top_confusions: int = 20,
) -> dict:
    """Per-character recall, diacritic and tone-only error rates, and top confusions.

    ``pairs`` holds (reference, hypothesis). Both sides are NFC-normalized and
    aligned per pair with a traced Levenshtein alignment on characters.
    """
    per_char: dict[str, dict] = {}
    confusion_counts: dict[tuple[str, str], int] = {}
    diacritic_total = 0
    diacritic_errors = 0
    tone_only_errors = 0

    for ref, hyp in pairs:
        ref_nfc = unicodedata.normalize("NFC", ref)
        hyp_nfc = unicodedata.normalize("NFC", hyp)
        for ref_ch, hyp_ch in _align_chars(ref_nfc, hyp_nfc):
            if ref_ch is None:
                continue  # insertion: no reference character to score
            stats = per_char.setdefault(ref_ch, {"total": 0, "correct": 0, "recall": 0.0})
            stats["total"] += 1
            is_diacritic = _is_diacritic_letter(ref_ch)
            if is_diacritic:
                diacritic_total += 1
            if hyp_ch == ref_ch:
                stats["correct"] += 1
                continue

            key = (ref_ch, hyp_ch or "")
            confusion_counts[key] = confusion_counts.get(key, 0) + 1
            if (
                is_diacritic
                and hyp_ch is not None
                and _base_letter(hyp_ch) == _base_letter(ref_ch)
            ):
                diacritic_errors += 1
                if strip_tone(hyp_ch) == strip_tone(ref_ch):
                    tone_only_errors += 1

    for stats in per_char.values():
        stats["recall"] = stats["correct"] / stats["total"]

    ranked = sorted(confusion_counts.items(), key=lambda kv: (-kv[1], kv[0]))
    confusions = [
        {"ref": ref_ch, "hyp": hyp_ch, "count": count}
        for (ref_ch, hyp_ch), count in ranked[: max(top_confusions, 0)]
    ]

    return {
        "per_char": per_char,
        "tone_only_error_rate": (
            tone_only_errors / diacritic_total if diacritic_total else 0.0
        ),
        "diacritic_error_rate": (
            diacritic_errors / diacritic_total if diacritic_total else 0.0
        ),
        "confusions": confusions,
    }
