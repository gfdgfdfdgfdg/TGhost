"""Генерирует Assets.xcassets для TGhost: иконку 1024, AccentColor, LaunchBackground."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "TGhost" / "Resources" / "Assets.xcassets"

OBSIDIAN = (8, 9, 11)
GRAPHITE = (17, 20, 23)
EMERALD = (0, 223, 162)
DARK_EMERALD = (0, 107, 80)


def gradient(size: int) -> Image.Image:
    image = Image.new("RGB", (size, size), OBSIDIAN)
    draw = ImageDraw.Draw(image)
    for y in range(size):
        t = y / size
        r = int(GRAPHITE[0] * (1 - t) + 2 * t)
        g = int(GRAPHITE[1] * (1 - t) + 3 * t)
        b = int(GRAPHITE[2] * (1 - t) + 4 * t)
        draw.line([(0, y), (size, y)], fill=(r, g, b))
    return image


def make_icon(size: int = 1024) -> Image.Image:
    scale = 4
    canvas = size * scale
    image = gradient(canvas).convert("RGBA")
    draw = ImageDraw.Draw(image, "RGBA")

    from PIL import ImageFilter

    # Мягкое свечение под призраком (одна размытая сфера, без полос)
    glow = Image.new("RGBA", (canvas, canvas), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    radius = int(canvas * 0.34)
    cx, cy = canvas // 2, int(canvas * 0.50)
    gd.ellipse([cx - radius, cy - radius, cx + radius, cy + radius],
               fill=(*EMERALD, 70))
    glow = glow.filter(ImageFilter.GaussianBlur(canvas * 0.05))
    image.alpha_composite(glow)

    # Силуэт призрака: купол + плавная волна снизу (маска)
    import math

    w = int(canvas * 0.46)
    h = int(canvas * 0.50)
    left = canvas // 2 - w // 2
    top = int(canvas * 0.25)
    right = left + w
    base_y = top + int(h * 0.80)
    amplitude = h * 0.055
    period = w / 2.6
    bottom = base_y + amplitude

    mask = Image.new("L", (canvas, canvas), 0)
    mdraw = ImageDraw.Draw(mask)
    mdraw.rounded_rectangle([left, top, right, bottom], radius=w // 2, fill=255)

    wave = [
        (x, base_y + amplitude * math.sin(2 * math.pi * (x - left) / period))
        for x in range(int(left), int(right) + 1, 3)
    ]
    mdraw.polygon(wave + [(right, bottom + 20), (left, bottom + 20)], fill=0)

    ghost = Image.new("RGBA", (canvas, canvas), (*EMERALD, 0))
    ghost.putalpha(mask)

    # Тень под фигурой
    shadow = Image.new("RGBA", (canvas, canvas), (0, 0, 0, 0))
    sdraw = ImageDraw.Draw(shadow)
    sdraw.ellipse([left - int(w * 0.05), base_y - int(h * 0.05),
                   right + int(w * 0.05), base_y + int(h * 0.12)],
                  fill=(0, 0, 0, 90))
    shadow = shadow.filter(ImageFilter.GaussianBlur(canvas * 0.018))
    image.alpha_composite(shadow)
    image.alpha_composite(ghost)

    # Тёмные глаза
    eye_w, eye_h = int(w * 0.13), int(h * 0.16)
    eye_y = top + int(h * 0.30)
    for offset in (-int(w * 0.16), int(w * 0.16)):
        ex = canvas // 2 + offset
        draw.ellipse([ex - eye_w // 2, eye_y, ex + eye_w // 2, eye_y + eye_h],
                     fill=(*OBSIDIAN, 255))

    # Тонкая эмеральдовая рамка
    draw.rounded_rectangle(
        [int(canvas * 0.04), int(canvas * 0.04), int(canvas * 0.96), int(canvas * 0.96)],
        radius=int(canvas * 0.22),
        outline=(*EMERALD, 40),
        width=max(2, canvas // 220),
    )

    return image.resize((size, size), Image.LANCZOS).convert("RGB")


def write_json(path: Path, payload: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")


def main() -> None:
    icon = make_icon()
    icon_dir = ASSETS / "AppIcon.appiconset"
    icon_dir.mkdir(parents=True, exist_ok=True)
    icon.save(icon_dir / "AppIcon-1024.png")

    write_json(ASSETS / "Contents.json", {"info": {"author": "xcode", "version": 1}})
    write_json(icon_dir / "Contents.json", {
        "images": [{
            "filename": "AppIcon-1024.png",
            "idiom": "universal",
            "platform": "ios",
            "size": "1024x1024",
        }],
        "info": {"author": "xcode", "version": 1},
    })

    def colorset(name: str, hex_value: str) -> None:
        write_json(ASSETS / f"{name}.colorset" / "Contents.json", {
            "colors": [{
                "color": {
                    "color-space": "srgb",
                    "components": {
                        "alpha": "1.000",
                        "blue": f"0x{int(hex_value[4:6], 16):02X}",
                        "green": f"0x{int(hex_value[2:4], 16):02X}",
                        "red": f"0x{int(hex_value[0:2], 16):02X}",
                    },
                },
                "idiom": "universal",
            }],
            "info": {"author": "xcode", "version": 1},
        })

    colorset("AccentColor", "00DFA2")
    colorset("LaunchBackground", "08090B")

    print(f"icon: {icon_dir / 'AppIcon-1024.png'}")


if __name__ == "__main__":
    main()
