"""Generates LingoKey's original app icon.

No external artwork or font files are bundled with the project; this script
renders a simple geometric icon with Pillow using a locally installed system
font. Run from the repository root:

    python Scripts/generate_app_icon.py

The output is LingoKey/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png.
"""

from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

SIZE = 1024
ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "LingoKey" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon-1024.png"


def find_font(*candidates: str) -> str | None:
    for candidate in candidates:
        path = Path(candidate)
        if path.exists():
            return str(path)
    return None


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def make_background() -> Image.Image:
    image = Image.new("RGB", (SIZE, SIZE), (10, 92, 85))
    pixels = image.load()
    start = (8, 74, 69)
    end = (14, 122, 112)
    for y in range(SIZE):
        t = y / (SIZE - 1)
        # Slight diagonal shift keeps the gradient from looking flat.
        for x in range(SIZE):
            u = min(1.0, max(0.0, (x / (SIZE - 1)) * 0.35 + t * 0.65))
            pixels[x, y] = (
                round(lerp(start[0], end[0], u)),
                round(lerp(start[1], end[1], u)),
                round(lerp(start[2], end[2], u)),
            )
    return image


def rounded_key(size: tuple[int, int], radius: int, fill: tuple[int, int, int, int]) -> Image.Image:
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    draw.rounded_rectangle((0, 0, size[0] - 1, size[1] - 1), radius=radius, fill=fill)
    return layer


def draw_swap_arrows(draw: ImageDraw.ImageDraw, cx: int, cy: int, color: tuple[int, int, int, int]) -> None:
    """Two small opposing arrows between the letters, drawn as geometry."""
    width = 9
    # Top arrow points right.
    draw.line((cx - 34, cy - 16, cx + 26, cy - 16), fill=color, width=width)
    draw.polygon(
        [(cx + 26, cy - 30), (cx + 46, cy - 16), (cx + 26, cy - 2)],
        fill=color,
    )
    # Bottom arrow points left.
    draw.line((cx - 26, cy + 16, cx + 34, cy + 16), fill=color, width=width)
    draw.polygon(
        [(cx - 26, cy + 2), (cx - 46, cy + 16), (cx - 26, cy + 30)],
        fill=color,
    )


def main() -> None:
    image = make_background().convert("RGBA")
    shadow = Image.new("RGBA", image.size, (0, 0, 0, 0))
    shadow_draw = ImageDraw.Draw(shadow)
    shadow_draw.rounded_rectangle(
        (212, 220, 812, 820),
        radius=150,
        fill=(0, 0, 0, 90),
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(22))
    image.alpha_composite(shadow)

    key = rounded_key((600, 600), 140, (247, 250, 249, 255))
    key_layer = Image.new("RGBA", image.size, (0, 0, 0, 0))
    key_layer.alpha_composite(key, (212, 196))
    image.alpha_composite(key_layer)

    draw = ImageDraw.Draw(image)
    teal = (10, 92, 85, 255)

    bold_font = find_font(
        r"C:\Windows\Fonts\segoeuib.ttf",
        r"C:\Windows\Fonts\arialbd.ttf",
        "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    )
    # Letters are rendered only into the raster icon; no font file is shipped.
    if bold_font:
        font_a = ImageFont.truetype(bold_font, 300)
        draw.text((330, 510), "A", font=font_a, fill=teal, anchor="mm")
    else:
        # Geometric fallback: draw an A without a font.
        draw.line((300, 640, 380, 400), fill=teal, width=34)
        draw.line((380, 400, 460, 640), fill=teal, width=34)
        draw.line((330, 560, 430, 560), fill=teal, width=30)

    arabic_font_path = find_font(
        r"C:\Windows\Fonts\segoeui.ttf",
        r"C:\Windows\Fonts\arial.ttf",
        "/System/Library/Fonts/Supplemental/Arial.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    )
    if arabic_font_path:
        font_arabic = ImageFont.truetype(arabic_font_path, 270)
        draw.text((690, 520), "ع", font=font_arabic, fill=teal, anchor="mm")

    draw_swap_arrows(draw, 512, 520, teal)

    # Small keyboard-row motif under the key.
    for index, offset in enumerate((-56, 0, 56)):
        alpha = 150 if index != 1 else 210
        draw.rounded_rectangle(
            (512 + offset - 22, 872, 512 + offset + 22, 904),
            radius=12,
            fill=(255, 255, 255, alpha),
        )

    image = image.convert("RGB")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    image.save(OUT, "PNG", optimize=True)
    print(f"Wrote {OUT} ({OUT.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
