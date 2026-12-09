"""Synthetic Vietnamese handwriting-style coverage set + hand-writing sheet (OCR-07 Task 2).

Usage (Windows, Python env with Pillow):
    python tools/make_vi_coverage_set.py --font-dir C:\\Windows\\Fonts
    python tools/make_vi_coverage_set.py --font-dir C:\\Windows\\Fonts --emit-fixtures test/fixtures/ocr
    python tools/make_vi_coverage_set.py --font-dir C:\\Windows\\Fonts --write-sheet docs/ocr-improvement/phieu-viet-tay.md

Fonts are only read from --font-dir; nothing is downloaded. Fonts that do not draw every
Vietnamese letter (and the sentence punctuation) are skipped and reported by name.
"""

from __future__ import annotations

import argparse
import json
import random
import string
import sys
from collections import Counter
from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter, ImageFont

from ocr_metrics import VIETNAMESE_LETTERS

TOOLS_DIR = Path(__file__).resolve().parent
REPO_ROOT = TOOLS_DIR.parent
DEFAULT_OUT_DIR = REPO_ROOT / "datasets" / "ocr_eval" / "synthetic_vi"

# Conditions used for the generated dataset (manifest.json).
DATASET_CONDITIONS: tuple[str, ...] = ("clear", "tilt_2", "tilt_5", "dim", "grid", "blur", "long_line")
# Tilt angles in degrees; tilt_3 exists only for the committed test fixture.
_TILT_DEGREES: dict[str, int] = {"tilt_2": 2, "tilt_3": 3, "tilt_5": 5}
RENDER_CONDITIONS: tuple[str, ...] = ("clear", "tilt_2", "tilt_3", "tilt_5", "dim", "grid", "blur", "long_line")

LONG_LINE_MIN_CHARS = 90
_FONT_SIZES: tuple[int, ...] = (40, 44, 48, 52)
_INK = (25, 25, 35)
_GRID_BLUE = (176, 208, 232)
_WHITE = (255, 255, 255)
_PROBE_CHARS = VIETNAMESE_LETTERS + string.ascii_letters + string.digits + string.punctuation
_NOTDEF_PROBE = "\uffff"

# Natural Vietnamese sentences and headings (fixed order, deterministic).
_NATURAL_SENTENCES: tuple[str, ...] = (
    "Hôm nay trời mưa nhỏ, em mang theo áo khoác và ô đi học sớm.",
    "Bà ngoại thường kể chuyện về những ngày còn ở quê, nơi có cánh đồng lúa xanh mướt và dòng sông hiền hòa.",
    "Thầy giáo dặn chúng em viết chữ đều nét, giữ vở sạch và ngồi thẳng lưng khi làm bài tập về nhà.",
    "Ở chợ Bến Thành, người bán hàng vui vẻ mời khách mua rau củ, trái cây tươi ngon từ các vùng quê.",
    "Đường phố Hà Nội buổi sáng đông đúc xe cộ, tiếng chuông xe đạp vang lên giữa phố cổ yên bình.",
    "Chị Thủy học nấu món phở bò, chị nói rằng nước dùng phải trong và được ninh kỹ trong nhiều giờ liền.",
    "Ngày mai cả lớp sẽ đi tham quan bảo tàng, mỗi học sinh cần chuẩn bị bút chì, giấy nháp và một chai nước.",
    "Mẹ dặn con nhớ ăn đủ rau xanh, uống nhiều nước và đi ngủ đúng giờ để sức khỏe luôn tốt.",
    "Khi viết tay, người ta cần giữ tư thế ngồi thoải mái, cầm bút nhẹ tay và viết từng dòng thẳng hàng.",
    "Cuối tuần, gia đình tôi thường đạp xe ra bờ hồ, ngắm hoàng hôn và trò chuyện về những dự định trong tương lai.",
    "Tiếng sáo trúc vọng qua mái đình làng, khiến ai đi ngang cũng phải dừng chân lắng nghe một lúc.",
    "Quê hương là nơi con người được sinh ra, lớn lên và giữ mãi những kỷ niệm đẹp về tuổi thơ.",
    "Cô giáo kiểm tra bài viết của từng bạn, khen những bài viết cẩn thận và góp ý nhẹ nhàng cho bài còn ngắn.",
    "Ngoài trời mưa phùn, trong quán cà phê nhỏ ven đường có chàng trai đang đọc sách và uống trà gừng.",
    "Giữa ngày hè oi ả, một cơn mưa rào bất chợt kéo về, làm mát cả con phố đang nóng như đổ lửa.",
    "Dưới ánh đèn vàng, mẹ vá lại chiếc áo cũ cho em, mũi kim lướt nhẹ trên vải như đang kể chuyện.",
    "Mèo con nằm ngủ dưới bóng cây, vẫn chưa chịu dậy dù nắng đã lên cao.",
    "Nếu ai hỏi lẽ phải, cô ấy sẽ nói thẳng và không ngần ngại dẫn chứng rõ ràng.",
    "Bạn Mỹ kể rằng tỷ số trận đấu hôm qua thật sát sao, còn quận lỵ thì vẫn chưa xem.",
    "Ngày xưa, cả làng cùng nhau sửa lại cây cầu tre, mỗi người góp một tay để sự việc được hoàn thành.",
    "Mặt bàn gỗ nhẵn bóng được lau bằng khăn ẩm, chiếc bình hoa đặt giữa phòng trông thật ấm cúng.",
    "Trong trò chơi chẵn lẻ, các bạn nhỏ reo hò thích thú, tiếng cười vang cả sân đình làng.",
    "Chị Hằng xếp sách vở gọn gàng, rồi nhắc em trai đừng quên mang theo bút, thước và tập vở ô ly.",
    "Ông Ẩn ở đầu làng nổi tiếng hiền lành, ông hay mang rau xanh và trái chín biếu hàng xóm.",
    "CHIM ÉN BAY LƯỢN TRÊN BẦU TRỜI, BÉ ĐỨNG DƯỚI MÁI HIÊN.",
    "ĐỊA CHỈ: SỐ 12 ĐƯỜNG LÊ LỢI, PHƯỜNG ĐỒNG XUÂN, QUẬN HOÀN KIẾM.",
    "MỸ THUẬT VÀ TỶ LỆ TỴ TRONG BÀI TẬP CHỮ ĐẸP.",
    "GIỮ GÌN CHIẾC VÕ CŨ, ĐỒNG HỒ TỦ GỖ VẪN NGUYÊN VẸN.",
    "ỨNG DỤNG NHẬN DIỆN CHỮ VIẾT TAY, HỖ TRỢ ĐỌC TỪ ẢNH CHỤP.",
)
_PRACTICE_ROW_LETTERS = 24


def _practice_rows(min_per_letter: int, natural: tuple[str, ...]) -> list[str]:
    """Tonal practice rows for letters still short of min_per_letter after the natural sentences."""
    counts = Counter("".join(natural))
    need = {ch: max(0, min_per_letter - counts[ch]) for ch in VIETNAMESE_LETTERS}
    queue: list[str] = []
    while any(need.values()):
        queue.extend(ch for ch in VIETNAMESE_LETTERS if need[ch] > 0)
        for ch in VIETNAMESE_LETTERS:
            if need[ch] > 0:
                need[ch] -= 1
    return [
        " ".join(queue[i : i + _PRACTICE_ROW_LETTERS])
        for i in range(0, len(queue), _PRACTICE_ROW_LETTERS)
    ]


def build_coverage_sentences(min_per_letter: int = 3) -> list[str]:
    """Natural sentences, then tonal practice rows covering any letter still below min_per_letter."""
    natural = _NATURAL_SENTENCES
    return list(natural) + _practice_rows(min_per_letter, natural)


def _sentence_chars() -> set[str]:
    return set("".join(build_coverage_sentences())) - {" "}


def _glyph_bytes(font: ImageFont.FreeTypeFont, ch: str) -> bytes:
    size = font.size
    image = Image.new("L", (size * 2, size * 2), 0)
    ImageDraw.Draw(image).text((size // 2, size // 2), ch, font=font, fill=255)
    return image.tobytes()


def font_supported_chars(font_path: str) -> set[str]:
    """Characters from the probe set that the font draws with a glyph other than .notdef."""
    try:
        font = ImageFont.truetype(font_path, 64)
        notdef = _glyph_bytes(font, _NOTDEF_PROBE)
        supported = {" "}
        for ch in _PROBE_CHARS:
            if _glyph_bytes(font, ch) != notdef:
                supported.add(ch)
    except OSError:
        # Unreadable or corrupt font: it supports nothing, so it is skipped by the caller.
        return set()
    return supported


def split_fonts_by_coverage(font_paths: list[str]) -> tuple[list[str], list[tuple[str, int]]]:
    """Return (fonts covering every Vietnamese letter and sentence character, [(skipped font, missing count)])."""
    required = set(VIETNAMESE_LETTERS) | _sentence_chars()
    qualifying: list[str] = []
    skipped: list[tuple[str, int]] = []
    for path in font_paths:
        missing = required - font_supported_chars(path)
        if missing:
            skipped.append((path, len(missing)))
        else:
            qualifying.append(path)
    return qualifying, skipped


def discover_font_files(font_dir: str) -> list[str]:
    """Top-level .ttf/.otf files in font_dir, sorted by name."""
    root = Path(font_dir)
    return sorted(
        str(p) for p in root.iterdir() if p.is_file() and p.suffix.lower() in {".ttf", ".otf"}
    )


@lru_cache(maxsize=None)
def _load_font(font_path: str, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(font_path, size)


def _draw_grid(draw: ImageDraw.ImageDraw, width: int, height: int, step: int) -> None:
    for x in range(0, width, step):
        draw.line([(x, 0), (x, height)], fill=_GRID_BLUE, width=1)
    for y in range(0, height, step):
        draw.line([(0, y), (width, y)], fill=_GRID_BLUE, width=1)


def _render_lines(lines: list[str], font: ImageFont.FreeTypeFont, rng: random.Random, grid: bool) -> Image.Image:
    size = font.size
    margin = int(size * 0.6)
    line_height = int(size * 1.6)
    longest = max(lines, key=len)
    text_width = max(font.getlength(line) for line in lines) + 2 * len(longest)
    width = int(text_width) + 2 * margin
    height = len(lines) * line_height + 2 * margin
    image = Image.new("RGB", (width, height), _WHITE)
    draw = ImageDraw.Draw(image)
    if grid:
        _draw_grid(draw, width, height, step=int(size * 0.9))
    for row, line in enumerate(lines):
        x = float(margin)
        y = margin + row * line_height
        for ch in line:
            draw.text((round(x), y + rng.randint(-2, 2)), ch, font=font, fill=_INK)
            x += font.getlength(ch) + rng.randint(-1, 1)
    return image


def _dim(image: Image.Image) -> Image.Image:
    dimmed = ImageEnhance.Brightness(image).enhance(0.72)
    width, height = dimmed.size
    shade = Image.new("L", (width, height), 255)
    shade_draw = ImageDraw.Draw(shade)
    for x in range(width):
        shade_draw.line([(x, 0), (x, height)], fill=int(255 - 90 * x / max(1, width - 1)))
    return ImageChops.multiply(dimmed, Image.merge("RGB", (shade, shade, shade)))


def render_sample_info(
    text: str, font_path: str, condition: str, rng: random.Random
) -> tuple[Image.Image, int | None]:
    """Render text in a condition. Returns (image, signed tilt in degrees or None)."""
    if condition not in RENDER_CONDITIONS:
        raise ValueError(f"unknown condition: {condition!r}")
    if condition == "long_line":
        line = " ".join(text.split())
        if len(line) < LONG_LINE_MIN_CHARS:
            raise ValueError(f"long_line needs at least {LONG_LINE_MIN_CHARS} characters, got {len(line)}")
        lines = [line]
    else:
        lines = [ln.strip() for ln in text.split("\n") if ln.strip()]
        if not lines:
            raise ValueError("text is empty")

    font = _load_font(font_path, rng.choice(_FONT_SIZES))
    image = _render_lines(lines, font, rng, grid=condition == "grid")

    tilt: int | None = None
    if condition in _TILT_DEGREES:
        tilt = _TILT_DEGREES[condition] * rng.choice((-1, 1))
        image = image.rotate(tilt, resample=Image.Resampling.BICUBIC, expand=True, fillcolor=_WHITE)
    elif condition == "dim":
        image = _dim(image)
    elif condition == "blur":
        image = image.filter(ImageFilter.GaussianBlur(radius=0.9))
    return image, tilt


def render_sample(text: str, font_path: str, condition: str, rng: random.Random) -> Image.Image:
    image, _ = render_sample_info(text, font_path, condition, rng)
    return image


def _long_line_text(items: list[str], start: int) -> str:
    parts: list[str] = []
    index = start
    while sum(len(p) + 1 for p in parts) < LONG_LINE_MIN_CHARS:
        parts.append(items[index % len(items)])
        index += 1
    return " ".join(parts)


def _entry(entry_id: str, image_rel: str, text: str, condition: str, font: str, tilt: int | None) -> dict:
    entry = {
        "id": entry_id,
        "image": image_rel,
        "ground_truth": text,
        "condition": condition,
        "writer": Path(font).stem,
    }
    if tilt is not None:
        entry["tilt_degrees"] = tilt
    return entry


def build_dataset(out_dir: Path, fonts: list[str], seed: int) -> list[dict]:
    """Render every item under every dataset condition and write images/ and manifest.json."""
    if not fonts:
        raise ValueError("no fonts to render with")
    items = build_coverage_sentences()
    rng = random.Random(seed)
    (out_dir / "images").mkdir(parents=True, exist_ok=True)
    entries: list[dict] = []
    for c_index, condition in enumerate(DATASET_CONDITIONS):
        for i, item in enumerate(items):
            font = fonts[(c_index + i) % len(fonts)]
            text = _long_line_text(items, i) if condition == "long_line" else item
            image, tilt = render_sample_info(text, font, condition, rng)
            entry_id = f"{condition}_{i:03d}"
            image_rel = f"images/{entry_id}.png"
            image.save(out_dir / image_rel, optimize=True)
            entries.append(_entry(entry_id, image_rel, text, condition, font, tilt))
    (out_dir / "manifest.json").write_text(
        json.dumps(entries, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    return entries


def build_fixtures(out_dir: Path, font: str, seed: int) -> list[dict]:
    """Write clear.png, tilt_3.png, long_line.png and expected.json with the ground truth."""
    items = build_coverage_sentences()
    rng = random.Random(seed)
    out_dir.mkdir(parents=True, exist_ok=True)
    specs = (
        ("clear", "clear", items[0]),
        ("tilt_3", "tilt_3", items[1]),
        ("long_line", "long_line", _long_line_text(items, 0)),
    )
    entries: list[dict] = []
    for name, condition, text in specs:
        image, tilt = render_sample_info(text, font, condition, rng)
        image.save(out_dir / f"{name}.png", optimize=True)
        entries.append(_entry(name, f"{name}.png", text, condition, font, tilt))
    (out_dir / "expected.json").write_text(
        json.dumps(entries, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    return entries


_CAPTURE_CONDITIONS: tuple[tuple[str, str, str], ...] = (
    ("thẳng", "clear", "Chụp vuông góc, đủ sáng, khung hình chứa trọn tờ giấy."),
    ("nghiêng", "tilt", "Điện thoại nghiêng tự nhiên khoảng 3 đến 8 độ so với trang giấy."),
    ("thiếu sáng", "dim", "Tắt bớt đèn, chụp trong phòng hơi tối, không dùng đèn flash."),
    ("vở ô ly", "grid", "Viết trên vở ô ly, chụp cả đường kẻ ô."),
    ("dòng dài", "long_line", "Viết hai câu nối liền thành một dòng, tổng từ 90 ký tự trở lên."),
)


def render_sheet() -> str:
    """Vietnamese Markdown sheet: sentences to hand-write, capture conditions, manifest sample."""
    items = build_coverage_sentences()
    lines: list[str] = [
        "# Phiếu viết tay cho bộ đo OCR",
        "",
        "Phiếu này dùng để tạo bộ ảnh chữ viết tay thật, đo bằng `tools/benchmark_ocr.py`.",
        "Sinh tự động bởi `tools/make_vi_coverage_set.py --write-sheet`; không sửa tay phần danh sách câu.",
        "",
        "## 1. Danh sách cần viết tay",
        "",
        "Mỗi dòng viết đúng từng chữ, giữ nguyên dấu thanh. Các dòng luyện dấu cuối phiếu",
        "là để phủ đủ chữ có dấu, viết đúng thứ tự và khoảng cách như trong phiếu.",
        "",
    ]
    for number, item in enumerate(items, start=1):
        lines.append(f"{number}. {item}")
    lines += [
        "",
        "## 2. Điều kiện cần chụp",
        "",
        "| Điều kiện trong manifest | Cách chụp | Ghi chú |",
        "| --- | --- | --- |",
    ]
    for label, condition, how in _CAPTURE_CONDITIONS:
        lines.append(f"| `{condition}` ({label}) | {how} | Ghi `condition` là `{condition}` |")
    sample_conditions = ("clear", "grid", "dim")
    sample = [
        {
            "id": f"hw_{i:03d}",
            "image": f"images/hw_{i:03d}.jpg",
            "ground_truth": items[i - 1],
            "condition": sample_conditions[i - 1],
            "writer": "tv1",
        }
        for i in range(1, 4)
    ]
    lines += [
        "",
        "## 3. Manifest mẫu (điền sẵn `ground_truth`)",
        "",
        "Thay `writer` bằng tên viết tắt của người viết. Đường dẫn ảnh là thư mục `datasets/ocr_eval/images/`.",
        "",
        "```json",
        json.dumps(sample, ensure_ascii=False, indent=2),
        "```",
        "",
    ]
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--font-dir", required=True, help="directory with .ttf/.otf fonts (never downloaded)")
    parser.add_argument("--out-dir", default=str(DEFAULT_OUT_DIR), help="dataset output directory")
    parser.add_argument("--seed", type=int, default=7)
    parser.add_argument("--emit-fixtures", metavar="DIR", help="write clear.png, tilt_3.png, long_line.png, expected.json")
    parser.add_argument("--write-sheet", metavar="MD", help="write the Vietnamese handwriting sheet")
    args = parser.parse_args(argv)

    font_files = discover_font_files(args.font_dir)
    qualifying, skipped = split_fonts_by_coverage(font_files)
    for path, missing in skipped:
        print(f"skipped {Path(path).name}: {missing} required characters not drawn")
    if not qualifying:
        print(
            f"error: no font in {args.font_dir} covers every Vietnamese letter; "
            "add a font with full Vietnamese coverage",
            file=sys.stderr,
        )
        return 1
    print("fonts used: " + ", ".join(Path(p).name for p in qualifying))

    out_dir = Path(args.out_dir)
    entries = build_dataset(out_dir, qualifying, args.seed)
    print(f"wrote {len(entries)} entries to {out_dir / 'manifest.json'}")

    if args.emit_fixtures:
        build_fixtures(Path(args.emit_fixtures), qualifying[0], args.seed)
        print(f"wrote fixtures to {args.emit_fixtures}")

    if args.write_sheet:
        sheet_path = Path(args.write_sheet)
        sheet_path.parent.mkdir(parents=True, exist_ok=True)
        sheet_path.write_text(render_sheet(), encoding="utf-8")
        print(f"wrote sheet to {sheet_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
