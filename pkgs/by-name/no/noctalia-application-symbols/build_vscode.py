"""Build a VS Code extension with a product icon theme of the desktop's symbols.

usage: build_vscode.py <phosphor core source> <extension directory>
"""

import json
import sys
import tomllib
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.svgLib.path import parse_path
from geometry import BOX, fitted, place, to_svg_data
from symbols import Symbols

HERE = Path(__file__).parent
UNITS = 1024
FIRST_CODEPOINT = 0xE000
# Units trimmed from each side of the box, as in the desktop's icon theme.
MARGIN = 10
# Close to the edges, for the icons VS Code draws at 12 px.
COMPACT_MARGIN = 24
FAMILY = "noctalia-symbols"
THEME = {"id": "noctalia-symbols", "label": "Noctalia Symbols"}


def glyph(shape, margin):
    side = BOX - margin * 2
    scale = UNITS / side
    pen = TTGlyphPen(None)
    quadratic = Cu2QuPen(pen, max_err=1, reverse_direction=True)
    # The em box is the cell: the top of the artwork is at UNITS, the bottom at 0.
    move = (scale, 0, 0, -scale, -margin * scale, UNITS + margin * scale)
    parse_path(to_svg_data(fitted(shape, margin), 3), TransformPen(quadratic, move))
    return pen.glyph()


# Codicon -> (symbol, margin, scale) for every codicon of the table.
def assignments(table):
    by_name = {}
    for symbol, names in table["symbols"].items():
        for name in names.split():
            if name in by_name:
                raise ValueError(f"{name}: both {by_name[name][0]} and {symbol}")
            by_name[name] = (symbol, MARGIN, 1)
    for key, names in table["compact"].items():
        suffix = "compact" if key == "names" else key
        for name in names.split():
            by_name[f"{name}-{suffix}"] = (by_name[name][0], COMPACT_MARGIN, 1)
    for symbol, entry in table["reduced"].items():
        for name in entry["names"].split():
            by_name[name] = (symbol, MARGIN, entry["scale"])
    return by_name


def main():
    symbols = Symbols(Path(sys.argv[1]))
    output = Path(sys.argv[2])
    table = tomllib.loads((HERE / "vscode.toml").read_text())
    glyphs, characters, icons = {".notdef": TTGlyphPen(None).glyph()}, {}, {}
    for name, key in assignments(table).items():
        symbol, margin, scale = key
        glyph_name = f"{symbol}.{margin}.{scale}"
        if glyph_name not in glyphs:
            shape = symbols(symbol)[0]
            if scale != 1:
                middle = BOX / 2 * (1 - scale)
                shape = place(shape, scale, middle, middle)
            glyphs[glyph_name] = glyph(shape, margin)
            characters[glyph_name] = FIRST_CODEPOINT + len(characters)
        icons[name] = {"fontCharacter": f"\\{characters[glyph_name]:X}"}

    font = FontBuilder(UNITS, isTTF=True)
    font.setupGlyphOrder(list(glyphs))
    font.setupCharacterMap({code: name for name, code in characters.items()})
    font.setupGlyf(glyphs)
    font.setupHorizontalMetrics({
        name: (UNITS, shape.xMin if shape.numberOfContours else 0)
        for name, shape in glyphs.items()
    })
    font.setupHorizontalHeader(ascent=UNITS, descent=0)
    font.setupOS2(
        sTypoAscender=UNITS,
        sTypoDescender=0,
        sTypoLineGap=0,
        usWinAscent=UNITS,
        usWinDescent=0,
    )
    font.setupNameTable({"familyName": FAMILY, "styleName": "Regular"})
    font.setupPost()
    font.updateHead(created=0, modified=0)
    font.font.recalcTimestamp = False
    font.font.flavor = "woff"

    (output / "theme").mkdir(parents=True, exist_ok=True)
    font.save(output / "theme" / f"{FAMILY}.woff")
    theme = {
        "fonts": [
            {
                "id": FAMILY,
                "src": [{"path": f"./{FAMILY}.woff", "format": "woff"}],
                "weight": "normal",
                "style": "normal",
            }
        ],
        "iconDefinitions": icons,
    }
    package = {
        "name": THEME["id"],
        "displayName": THEME["label"],
        "description": "The desktop's symbols as VS Code's product icons",
        "publisher": "local",
        "version": "1.0.0",
        "engines": {"vscode": "^1.53.0"},
        "categories": ["Themes"],
        # A theme: it runs where the window is, never on a remote host.
        "extensionKind": ["ui"],
        "contributes": {
            "productIconThemes": [{**THEME, "path": "./theme/product-icons.json"}]
        },
    }
    for path, data in (("theme/product-icons.json", theme), ("package.json", package)):
        (output / path).write_text(json.dumps(data, indent=1) + "\n")


if __name__ == "__main__":
    main()
