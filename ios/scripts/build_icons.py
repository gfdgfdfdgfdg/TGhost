#!/usr/bin/env python3
"""Скачивает SVG-иконки Lucide (ISC) в design/icons и генерирует Swift-файл.

Иконки не рисуются вручную: берутся готовые SVG из lucide-static и
конвертируются в SwiftUI-пути. Запуск:

    python scripts/build_icons.py            # скачать + сгенерировать
    python scripts/build_icons.py --offline  # только сгенерировать

Новые иконки: добавь имя Lucide в ICONS и перезапусти.
"""

from __future__ import annotations

import argparse
import re
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SVG_DIR = ROOT / "design" / "icons"
OUT = ROOT / "TGhost" / "Theme" / "Icons.swift"
SOURCE = "https://unpkg.com/lucide-static@0.468.0/icons/{name}.svg"

# Swift-идентификатор -> имя файла Lucide
ICONS: dict[str, str] = {
    "ghost": "ghost",
    "messageCircle": "message-circle",
    "search": "search",
    "settings": "settings-2",
    "sliders": "sliders-horizontal",
    "eyeOff": "eye-off",
    "eye": "eye",
    "bellOff": "bell-off",
    "trash": "trash-2",
    "image": "image",
    "arrowUp": "arrow-up",
    "chevronLeft": "chevron-left",
    "chevronRight": "chevron-right",
    "chevronDown": "chevron-down",
    "check": "check",
    "checkCheck": "check-check",
    "paperclip": "paperclip",
    "mic": "mic",
    "user": "user",
    "users": "users",
    "hash": "hash",
    "radio": "radio",
    "lock": "lock",
    "wifiOff": "wifi-off",
    "shield": "shield-check",
    "clock": "clock",
    "more": "ellipsis",
    "reply": "reply",
    "copy": "copy",
    "close": "x",
    "camera": "camera",
    "folder": "folder",
    "star": "star",
    "archive": "archive",
    "activity": "activity",
    "key": "key-round",
    "smartphone": "smartphone",
    "logout": "log-out",
    "plus": "plus",
    "download": "download",
    "zap": "zap",
    "moon": "moon",
    "sparkles": "sparkles",
    "info": "info",
    "pin": "pin",
    "volumeOff": "volume-x",
    "edit": "square-pen",
    "scan": "scan-line",
    "messageSquare": "message-square",
    "arrowLeft": "arrow-left",
    "refresh": "refresh-cw",
    "filter": "list-filter",
    "send": "send",
    "atSign": "at-sign",
    "bookmark": "bookmark",
    "music": "music",
    "file": "file-text",
    "video": "video",
}

ATTRS = {
    "path": ("d",),
    "circle": ("cx", "cy", "r"),
    "ellipse": ("cx", "cy", "rx", "ry"),
    "line": ("x1", "y1", "x2", "y2"),
    "rect": ("x", "y", "width", "height", "rx", "ry"),
    "polyline": ("points",),
    "polygon": ("points",),
}


def fetch(name: str) -> str:
    url = SOURCE.format(name=name)
    req = urllib.request.Request(url, headers={"User-Agent": "TGhost-icon-builder/1.0"})
    with urllib.request.urlopen(req, timeout=30) as response:
        return response.read().decode("utf-8")


def numbers(value: str) -> list[float]:
    found = re.findall(r"-?\d+(?:\.\d+)?", value)
    return [float(item) for item in found]


def parse(svg: str) -> list[tuple[str, dict[str, str]]]:
    elements: list[tuple[str, dict[str, str]]] = []
    body = svg[svg.find(">") + 1:]
    for tag, attrs in ATTRS.items():
        for match in re.finditer(rf"<{tag}\s([^>]*?)/?>", body, flags=re.S):
            raw = match.group(1)
            values: dict[str, str] = {}
            for attr in attrs:
                found = re.search(rf'{attr}="([^"]*)"', raw)
                if found:
                    values[attr] = found.group(1)
            if values:
                elements.append((tag, values))
    return elements


def swift_number(value: float) -> str:
    return str(int(value)) if value == int(value) else f"{value:g}"


def emit(name: str, elements: list[tuple[str, dict[str, str]]]) -> str:
    lines: list[str] = [f"    static let {name} = SVGIcon(elements: ["]
    for tag, attrs in elements:
        if tag == "path":
            d = attrs["d"].replace("\\", "\\\\").replace('"', '\\"')
            lines.append(f'        .path("{d}"),')
        elif tag == "circle":
            cx, cy, r = (float(attrs[k]) for k in ("cx", "cy", "r"))
            lines.append(f"        .circle(cx: {swift_number(cx)}, cy: {swift_number(cy)}, r: {swift_number(r)}),")
        elif tag == "ellipse":
            cx, cy, rx, ry = (float(attrs[k]) for k in ("cx", "cy", "rx", "ry"))
            lines.append(
                f"        .ellipse(cx: {swift_number(cx)}, cy: {swift_number(cy)}, "
                f"rx: {swift_number(rx)}, ry: {swift_number(ry)}),"
            )
        elif tag == "line":
            x1, y1, x2, y2 = (float(attrs[k]) for k in ("x1", "y1", "x2", "y2"))
            lines.append(
                f"        .line(x1: {swift_number(x1)}, y1: {swift_number(y1)}, "
                f"x2: {swift_number(x2)}, y2: {swift_number(y2)}),"
            )
        elif tag == "rect":
            x = float(attrs["x"])
            y = float(attrs["y"])
            w = float(attrs["width"])
            h = float(attrs["height"])
            rx = float(attrs.get("rx", 0))
            lines.append(
                f"        .rect(x: {swift_number(x)}, y: {swift_number(y)}, "
                f"width: {swift_number(w)}, height: {swift_number(h)}, radius: {swift_number(rx)}),"
            )
        elif tag in ("polyline", "polygon"):
            pts = ",".join(swift_number(v) for v in numbers(attrs["points"]))
            lines.append(f'        .{tag}("{pts}"),')
    lines.append("    ])")
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--offline", action="store_true")
    args = parser.parse_args()

    SVG_DIR.mkdir(parents=True, exist_ok=True)
    blocks: list[str] = []
    missing: list[str] = []

    for swift_name, file_name in ICONS.items():
        target = SVG_DIR / f"{file_name}.svg"
        if not target.exists():
            if args.offline:
                missing.append(file_name)
                continue
            try:
                svg = fetch(file_name)
            except Exception as error:  # noqa: BLE001
                print(f"warn: {file_name}: {error}", file=sys.stderr)
                missing.append(file_name)
                continue
            target.write_text(svg, encoding="utf-8")
        else:
            svg = target.read_text(encoding="utf-8")
        elements = parse(svg)
        if not elements:
            print(f"warn: {file_name}: no vector elements", file=sys.stderr)
            continue
        blocks.append(emit(swift_name, elements))

    header = (
        "// Сгенерировано scripts/build_icons.py из design/icons/*.svg.\n"
        "// Иконки: Lucide (https://lucide.dev), лицензия ISC. Не редактировать вручную.\n\n"
        "import SwiftUI\n\n"
        "enum Lucide {\n"
    )
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(header + "\n\n".join(blocks) + "\n}\n", encoding="utf-8")

    print(f"icons: {len(blocks)} -> {OUT}")
    if missing:
        print(f"missing: {', '.join(missing)}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
