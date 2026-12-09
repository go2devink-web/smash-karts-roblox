#!/usr/bin/env python3
"""Build the Roblox experience thumbnail + icon from the gameplay screenshot.

Run: python tools/make_thumbnail.py
Outputs:
  docs/thumbnails/smash-karts-thumbnail-1920x1080.png
  docs/thumbnails/smash-karts-icon-512.png
"""

from __future__ import annotations

import pathlib
import math

from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps

ROOT = pathlib.Path(__file__).resolve().parents[1]
SHOT = ROOT / "docs" / "screenshots" / "gameplay.png"
OUT_DIR = ROOT / "docs" / "thumbnails"
FONT_IMPACT = "C:/Windows/Fonts/impact.ttf"
FONT_BOLD = "C:/Windows/Fonts/arialbd.ttf"

CYAN = (0, 234, 255)
PINK = (255, 62, 168)
YELLOW = (255, 214, 84)
DARK = (8, 10, 22)


def font(path: str, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(path, size)


def gradient(size: tuple[int, int], top: tuple[int, int, int], bottom: tuple[int, int, int]) -> Image.Image:
    w, h = size
    img = Image.new("RGB", size)
    d = ImageDraw.Draw(img)
    for y in range(h):
        t = y / max(1, h - 1)
        d.line([(0, y), (w, y)], fill=tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
    return img


def glow(size: tuple[int, int], center: tuple[int, int], radius: int, color: tuple[int, int, int], opacity: int) -> Image.Image:
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    x, y = center
    d.ellipse([x - radius, y - radius, x + radius, y + radius], fill=color + (opacity,))
    return layer.filter(ImageFilter.GaussianBlur(radius // 2))


def spaced_text(draw: ImageDraw.ImageDraw, xy, text: str, fnt, fill, spacing: int = 4, anchor=None):
    x, y = xy
    for ch in text:
        draw.text((x, y), ch, font=fnt, fill=fill, anchor=anchor)
        x += draw.textlength(ch, font=fnt) + spacing


def make_thumbnail() -> pathlib.Path:
    shot = Image.open(SHOT).convert("RGB")
    sw, sh = shot.size
    # Focus on the arena + gold kart, trimming the HUD corners and Studio bar.
    hero = ImageOps.fit(
        shot.crop((360, 80, min(sw, 1530), min(sh, 700))),
        (1620, 760),
        method=Image.LANCZOS,
    )

    W, H = 1920, 1080
    base = gradient((W, H), (9, 12, 30), (46, 12, 52)).convert("RGBA")

    base.alpha_composite(glow((W, H), (150, 760), 520, CYAN, 70))
    base.alpha_composite(glow((W, H), (1700, 220), 520, PINK, 70))

    # Neon perspective grid.
    grid = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grid)
    for x in range(-400, W + 400, 64):
        gd.line([(x, H), (W // 2 + int((x - W // 2) * 0.15), 620)], fill=CYAN + (20,), width=1)
    for y in range(620, H + 1, 46):
        gd.line([(0, y), (W, y)], fill=PINK + (16,), width=1)
    base.alpha_composite(grid)

    # Tilted hero screenshot with a neon glow.
    hero_rot = hero.rotate(-3.5, resample=Image.BICUBIC, expand=True)
    mask = Image.new("L", hero_rot.size, 0)
    md = ImageDraw.Draw(mask)
    md.rounded_rectangle([0, 0, hero_rot.size[0] - 1, hero_rot.size[1] - 1], radius=26, fill=255)
    hero_rot.putalpha(mask)

    glow_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gl = Image.new("RGBA", hero_rot.size, CYAN + (110,))
    gl.putalpha(hero_rot.getchannel("A"))
    glow_layer.paste(gl, (330, 300), gl)
    glow_layer = glow_layer.filter(ImageFilter.GaussianBlur(34))
    base.alpha_composite(glow_layer)
    base.alpha_composite(hero_rot, (330, 300))

    # Left-side darkening for readable type.
    shade = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shade)
    for x in range(0, 980):
        a = int(215 * (1 - x / 980) ** 1.4)
        sd.line([(x, 0), (x, H)], fill=(5, 7, 18, a))
    base.alpha_composite(shade)

    d = ImageDraw.Draw(base, "RGBA")

    # Diagonal accent bars.
    d.polygon([(0, 930), (520, 930), (430, 982), (0, 982)], fill=CYAN + (235,))
    d.polygon([(0, 986), (470, 986), (380, 1038), (0, 1038)], fill=PINK + (235,))

    # Title with offset glow copies.
    f_big = font(FONT_IMPACT, 210)
    for text, y in (("SMASH", 150), ("KARTS", 320)):
        for dx, dy, col in ((8, 8, PINK + (220,)), (-6, -6, CYAN + (200,)), (0, 0, (255, 255, 255, 255))):
            d.text((96 + dx, y + dy), text, font=f_big, fill=col, stroke_width=0)

    f_sub = font(FONT_BOLD, 38)
    spaced_text(d, (102, 535), "NEON KART BATTLE ARENA", f_sub, CYAN + (255,), spacing=3)

    f_feat = font(FONT_BOLD, 30)
    d.text((102, 600), "3 BOTS   •   LIVE MULTIPLAYER   •   GAME PASSES", font=f_feat, fill=(235, 240, 255, 240))

    # PLAY FREE pill.
    pill = [102, 670, 452, 754]
    d.rounded_rectangle(pill, radius=42, fill=YELLOW + (255,))
    d.rounded_rectangle([pill[0] + 5, pill[1] + 5, pill[2] - 5, pill[3] - 20], radius=38, fill=(255, 236, 150, 120))
    d.text((128, 686), "PLAY FREE", font=font(FONT_BOLD, 44), fill=(20, 16, 8, 255))

    # Small footer.
    d.text((102, 800), "ROBLOX  •  KART COMBAT", font=font(FONT_BOLD, 22), fill=(190, 200, 225, 200))

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    out = OUT_DIR / "smash-karts-thumbnail-1920x1080.png"
    base.convert("RGB").save(out, quality=95)
    return out


def make_icon() -> pathlib.Path:
    shot = Image.open(SHOT).convert("RGB")
    sw, sh = shot.size
    # Square crop around the gold kart.
    box = (760, max(0, sh - 470), 760 + 470, sh)
    crop = ImageOps.fit(shot.crop(box), (512, 512), method=Image.LANCZOS)

    icon = Image.new("RGB", (512, 512))
    icon.paste(crop, (0, 0))
    icon = icon.filter(ImageFilter.GaussianBlur(1.2))
    overlay = Image.new("RGBA", (512, 512), (5, 8, 20, 90))
    icon = Image.alpha_composite(icon.convert("RGBA"), overlay)

    d = ImageDraw.Draw(icon, "RGBA")
    # Neon frame + badge.
    d.rounded_rectangle([8, 8, 504, 504], radius=40, outline=CYAN + (255,), width=8)
    d.rounded_rectangle([20, 20, 492, 492], radius=32, outline=PINK + (180,), width=3)

    badge = [0, 386, 512, 512]
    d.rectangle(badge, fill=(8, 10, 22, 220))
    d.text((24, 400), "SMASH", font=font(FONT_IMPACT, 74), fill=(255, 255, 255, 255))
    d.text((250, 400), "KARTS", font=font(FONT_IMPACT, 74), fill=CYAN + (255,))

    out = OUT_DIR / "smash-karts-icon-512.png"
    icon.convert("RGB").save(out, quality=95)
    return out


if __name__ == "__main__":
    print(make_thumbnail())
    print(make_icon())
