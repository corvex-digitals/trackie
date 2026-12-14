"""Draws the Trackie logo: a check mark breaking out of an open progress ring.

One geometry, two outputs: SVG (scalable source) and PNG (supersampled with
Pillow). Run from the repo root:  python3 tool/make_logo.py
Writes assets/branding/.
"""

import math
import os

from PIL import Image, ImageDraw, ImageFont

OUT = "assets/branding"
ORANGE = "#EA6A3A"  # the app's primary colour (lib/app/theme/app_theme.dart)
INK = "#2A1A12"  # wordmark on light backgrounds
WHITE = "#FFFFFF"
FONT = "/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf"

# Geometry on a 1024 x 1024 canvas.
SIZE = 1024
CORNER = 230  # tile corner radius
CX = CY = 512
RING_R = 270  # ring centre line
RING_W = 84
GAP_FROM, GAP_TO = 18, 78  # ring opening, degrees clockwise from 12 o'clock
CHECK = [(350, 520), (470, 640), (742, 318)]  # tip runs out through the gap
CHECK_W = 96


def polar(bearing, r, cx=CX, cy=CY):
    a = math.radians(bearing)
    return cx + r * math.sin(a), cy - r * math.cos(a)


# ------------------------------------------------------------------- SVG


def mark_svg(color, scale=1.0, dx=0.0, dy=0.0):
    def p(x, y):
        return f"{x * scale + dx:.1f} {y * scale + dy:.1f}"

    start = polar(GAP_TO, RING_R)
    end = polar(GAP_FROM, RING_R)
    r = RING_R * scale
    ring = (f'<path d="M {p(*start)} A {r:.1f} {r:.1f} 0 1 1 {p(*end)}" fill="none" '
            f'stroke="{color}" stroke-width="{RING_W * scale:.1f}" stroke-linecap="round"/>')
    pts = " L ".join(p(*q) for q in CHECK)
    check = (f'<path d="M {pts}" fill="none" stroke="{color}" '
             f'stroke-width="{CHECK_W * scale:.1f}" stroke-linecap="round" stroke-linejoin="round"/>')
    return ring + check


def write_svg(name, body, w=SIZE, h=SIZE):
    with open(os.path.join(OUT, name), "w") as f:
        f.write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" '
                f'width="{w}" height="{h}">{body}</svg>\n')


# ------------------------------------------------------------------- PNG

SS = 4  # supersampling


def draw_mark(d, color, scale=1.0, dx=0.0, dy=0.0):
    s = SS * scale

    def p(x, y):
        return ((x * scale + dx) * SS, (y * scale + dy) * SS)

    cx, cy = p(CX, CY)
    r, w = RING_R * s, RING_W * s
    outer = r + w / 2
    # Pillow angles: from 3 o'clock, clockwise.
    d.arc([cx - outer, cy - outer, cx + outer, cy + outer],
          GAP_TO - 90, GAP_FROM - 90 + 360, fill=color, width=round(w))
    for b in (GAP_FROM, GAP_TO):
        x, y = polar(b, RING_R)
        x, y = p(x, y)
        d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=color)
    cw = CHECK_W * s
    pts = [p(*q) for q in CHECK]
    d.line(pts, fill=color, width=round(cw))
    for x, y in pts:
        d.ellipse([x - cw / 2, y - cw / 2, x + cw / 2, y + cw / 2], fill=color)


def canvas(w, h, bg=(0, 0, 0, 0)):
    img = Image.new("RGBA", (w * SS, h * SS), bg)
    return img, ImageDraw.Draw(img)


def finish(img, w, h):
    return img.resize((w, h), Image.LANCZOS)


def icon_png(size=SIZE, rounded=True):
    img, d = canvas(SIZE, SIZE)
    if rounded:
        d.rounded_rectangle([0, 0, SIZE * SS - 1, SIZE * SS - 1], CORNER * SS, fill=ORANGE)
    else:
        d.rectangle([0, 0, SIZE * SS, SIZE * SS], fill=ORANGE)
    draw_mark(d, WHITE)
    return finish(img, SIZE, SIZE).resize((size, size), Image.LANCZOS)


def foreground_png():
    """Android adaptive-icon foreground: the mark within the 66% safe zone."""
    img, d = canvas(SIZE, SIZE)
    scale = 0.62
    off = SIZE * (1 - scale) / 2
    draw_mark(d, WHITE, scale, off, off)
    return finish(img, SIZE, SIZE)


def wordmark_png(text_color, bg):
    w, h = 1600, 480
    img, d = canvas(w, h, bg)
    tile = 360
    y0 = (h - tile) / 2
    d.rounded_rectangle([60 * SS, y0 * SS, (60 + tile) * SS, (y0 + tile) * SS],
                        CORNER * tile / SIZE * SS, fill=ORANGE)
    draw_mark(d, WHITE, tile / SIZE, 60, y0)
    font = ImageFont.truetype(FONT, 230 * SS)
    box = d.textbbox((0, 0), "Trackie", font=font)
    d.text((480 * SS, (h * SS - (box[3] + box[1])) / 2), "Trackie", font=font, fill=text_color)
    return finish(img, w, h)


def preview_png(icon):
    """What the user sees: the icon large, at phone sizes on light and dark
    wallpapers, and the name beside it."""
    w, h = 1800, 1120
    sheet = Image.new("RGBA", (w, h), "#F6F1EC")
    sheet.alpha_composite(icon.resize((560, 560), Image.LANCZOS), (80, 70))
    sizes = (192, 144, 96, 64)
    for y, wallpaper in ((70, "#3B4A5A"), (360, "#16110E")):
        strip = Image.new("RGBA", (1040, 270), wallpaper)
        x = 50
        for s in sizes:
            strip.alpha_composite(icon.resize((s, s), Image.LANCZOS), (x, (270 - s) // 2))
            x += s + 70
        sheet.alpha_composite(strip, (700, y))
    light = wordmark_png(INK, (0, 0, 0, 0)).resize((800, 240), Image.LANCZOS)
    sheet.alpha_composite(light, (60, 760))
    dark = Image.new("RGBA", (880, 300), "#16110E")
    dark.alpha_composite(wordmark_png(WHITE, (0, 0, 0, 0)).resize((800, 240), Image.LANCZOS), (20, 30))
    sheet.alpha_composite(dark, (860, 730))
    return sheet


def main():
    os.makedirs(OUT, exist_ok=True)
    tile = (f'<rect width="{SIZE}" height="{SIZE}" rx="{CORNER}" fill="{ORANGE}"/>' + mark_svg(WHITE))
    write_svg("trackie-icon.svg", tile)
    write_svg("trackie-mark.svg", mark_svg(ORANGE))
    icon = icon_png()
    icon.save(os.path.join(OUT, "trackie-icon-1024.png"))
    icon_png(rounded=False).convert("RGB").save(os.path.join(OUT, "trackie-icon-square-1024.png"))
    foreground_png().save(os.path.join(OUT, "trackie-adaptive-foreground.png"))
    wordmark_png(INK, (0, 0, 0, 0)).save(os.path.join(OUT, "trackie-wordmark.png"))
    wordmark_png(WHITE, (0, 0, 0, 0)).save(os.path.join(OUT, "trackie-wordmark-white.png"))
    preview_png(icon).convert("RGB").save(os.path.join(OUT, "preview.png"))


if __name__ == "__main__":
    main()
