#!/usr/bin/env python3
"""Arma web/src/fonts/pixel-icons.woff2 con los dibujos de web/src/fonts/icons.txt.

  pip install fonttools brotli && python3 web/scripts/make-icon-font.py

Una fuente de colores (tablas COLR y CPAL: la entienden Chrome, Safari y Firefox). Cada punto mide lo mismo que uno de la letra de la
página, Jersey 10 (75 de 1400), y los renglones quedan igual de altos.
"""
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

FONTS = Path(__file__).resolve().parent.parent / "src" / "fonts"
UNITS, DOT, ASCENT, DESCENT = 1400, 75, 1125, -375
TEXT = 0xFFFF  # el color del texto


def read(text):
    palette, icons = {}, {}
    for line in text.splitlines():
        if line.startswith("palette "):
            palette = dict(c.split(":") for c in line.split()[1:])
        elif line.startswith("="):
            rows = icons[line[1:]] = []
        elif line and line[0] != "#":
            rows.append(line)
    return palette, icons


def outline(dots):
    """El contorno de esos puntos, como polígonos (un cuadradito por punto dejaría rayitas entre uno y otro)."""
    steps = {}
    for x, y in dots:
        for a, b, beyond in (
            ((x, y), (x, y + 1), (x - 1, y)),
            ((x, y + 1), (x + 1, y + 1), (x, y + 1)),
            ((x + 1, y + 1), (x + 1, y), (x + 1, y)),
            ((x + 1, y), (x, y), (x, y - 1)),
        ):
            if beyond not in dots:
                steps.setdefault(a, []).append(b)
    while steps:
        start = at = next(iter(steps))
        path, way = [], None
        while True:
            ways = steps[at]
            # (donde se tocan dos esquinas, dobla para no salirse de este pedazo)
            turn = [b for b in ways if way and (b[0] - at[0], b[1] - at[1]) == (way[1], -way[0])]
            to = turn[0] if turn else ways[0]
            ways.remove(to)
            if not ways:
                del steps[at]
            step = (to[0] - at[0], to[1] - at[1])
            if step != way:
                path.append(at)
            way, at = step, to
            if at == start:
                break
        yield path


def main():
    palette, icons = read((FONTS / "icons.txt").read_text(encoding="utf-8"))
    colors = [c for c in palette if palette[c] != "text"]
    empty = TTGlyphPen(None).glyph()
    glyphs, widths, layers, chars = {".notdef": empty, "blank": empty}, {".notdef": 700, "blank": 0}, {}, {0xFE0F: "blank"}

    def add(name, dots, width):
        pen = TTGlyphPen(None)
        for path in outline(dots):
            pen.moveTo(tuple(DOT * n for n in path[0]))
            for point in path[1:]:
                pen.lineTo(tuple(DOT * n for n in point))
            pen.closePath()
        glyphs[name], widths[name] = pen.glyph(), width

    for icon, rows in icons.items():
        name = f"u{ord(icon):04X}"
        chars[ord(icon)] = name
        width = DOT * (max(map(len, rows)) + 1)
        dots = {(x, len(rows) - 2 - y): c for y, row in enumerate(rows) for x, c in enumerate(row) if c != "."}
        add(name, set(dots), width)
        # Cada color va encima del anterior, que llega hasta abajo de él: así no se ve el fondo entre los dos
        used = sorted(set(dots.values()), key=list(palette).index)
        layers[name] = []
        for i, color in enumerate(used):
            layer = f"{name}.{i}"
            add(layer, {at for at, c in dots.items() if c in used[i:]}, width)
            layers[name].append((layer, colors.index(color) if color in colors else TEXT))

    font = FontBuilder(UNITS, isTTF=True)
    font.setupGlyphOrder(list(glyphs))
    font.setupCharacterMap(chars, uvs=[(c, 0xFE0F, None) for c in chars if c != 0xFE0F])
    font.setupGlyf(glyphs)
    font.setupHorizontalMetrics({n: (w, font.font["glyf"][n].xMin if glyphs[n].numberOfContours else 0) for n, w in widths.items()})
    font.setupHorizontalHeader(ascent=ASCENT, descent=DESCENT)
    font.setupOS2(sTypoAscender=ASCENT, sTypoDescender=DESCENT, sTypoLineGap=0, usWinAscent=ASCENT, usWinDescent=-DESCENT)
    font.setupNameTable({"familyName": "Pixel Icons", "styleName": "Regular"})
    font.setupPost()
    font.setupCOLR(layers)
    font.setupCPAL([[tuple(int(palette[c][i : i + 2], 16) / 255 for i in (0, 2, 4)) + (1,) for c in colors]])
    font.font.flavor = "woff2"
    font.save(FONTS / "pixel-icons.woff2")
    print(f"{len(icons)} íconos, {(FONTS / 'pixel-icons.woff2').stat().st_size} bytes")


main()
