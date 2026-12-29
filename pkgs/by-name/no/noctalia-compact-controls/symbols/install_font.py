"""Give a Tabler icon font this set's artwork.

usage: install_font.py <shell-glyphs.json> <font.ttf> <catalog.json>

New glyphs take free private-use codepoints, and the catalog's names point at
them. Names outside the set keep their Tabler icon. A catalog maps each name to
a codepoint (the greeter's) or to an entry with a codepoint (the shell's).
"""

import json
import sys
from pathlib import Path

from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.svgLib.path import parse_path
from fontTools.ttLib import TTFont

FIRST_CODEPOINT = 0xE000
# Height of an icon's centre above the baseline, in the font Tabler ships.
MIDDLE = 0.4
# Side of the square the artwork is drawn in.
BOX = 256


def outline(path, units):
    scale = units / BOX
    pen = TTGlyphPen(None)
    quadratic = Cu2QuPen(pen, max_err=units / 1000, reverse_direction=True)
    baseline = units * (MIDDLE + 0.5)
    parse_path(path, TransformPen(quadratic, (scale, 0, 0, -scale, 0, baseline)))
    return pen.glyph()


def main():
    glyphs = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    font_path, catalog_path = Path(sys.argv[2]), Path(sys.argv[3])
    catalog = json.loads(catalog_path.read_text(encoding="utf-8"))
    has_entries = any(isinstance(entry, dict) for entry in catalog.values())

    with TTFont(font_path) as font:
        # fontTools fills table fields when it reads them, so they are not declared.
        units = vars(font["head"])["unitsPerEm"]
        tables = [table for table in font["cmap"].tables if table.isUnicode()]
        order = list(font.getGlyphOrder())
        shared = {}
        codepoint = FIRST_CODEPOINT
        for name, path in glyphs.items():
            # Names that share a symbol share its glyph.
            if path not in shared:
                if any(codepoint in table.cmap for table in tables):
                    raise ValueError(f"codepoint U+{codepoint:04X} is taken")
                glyph_name = f"symbol.{name}"
                glyph = outline(path, units)
                glyph.recalcBounds(font["glyf"])
                font["glyf"][glyph_name] = glyph
                font["hmtx"][glyph_name] = (units, glyph.xMin)
                order.append(glyph_name)
                for table in tables:
                    table.cmap[codepoint] = glyph_name
                shared[path] = f"U+{codepoint:04X}"
                codepoint += 1
            if not has_entries:
                catalog[name] = shared[path]
            elif name.endswith("-backdrop"):
                catalog[name.removesuffix("-backdrop")]["backdrop"] = shared[path]
            else:
                category = catalog.get(name, {}).get("category", "System")
                catalog[name] = {"codepoint": shared[path], "category": category}
        font.setGlyphOrder(order)
        # Tabler's side bearings are all 0, which draws its icons against the left
        # edge of their square instead of where the artwork has them.
        metrics = font["hmtx"]
        for glyph_name in order:
            glyph = font["glyf"][glyph_name]
            if glyph.numberOfContours:
                metrics[glyph_name] = (metrics[glyph_name][0], glyph.xMin)
        font.recalcTimestamp = False
        font.save(font_path)

    catalog_path.write_text(
        json.dumps(catalog, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    print(f"{len(glyphs)} names, {len(shared)} glyphs")


if __name__ == "__main__":
    main()
