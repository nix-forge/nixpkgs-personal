"""Render the symbol set to plain filled SVG paths.

usage: build_symbols.py <phosphor core source> <output directory>

Phosphor's stroke sources are drawn again at this set's weight. drawn.py adds the
symbols whose shape or alignment Phosphor does not cover.
"""

import json
import re
import sys
import tomllib
from pathlib import Path

from defusedxml import ElementTree
from drawn import badged, boxed_symbols, knocked_out
from geometry import (
    BOX,
    HEAVY,
    STROKE,
    circle,
    fitted,
    from_element,
    mirrored,
    place,
    rounded_rect,
    slashed,
    stroked,
    to_svg_data,
    turned,
    union,
)

HERE = Path(__file__).parent
# Fixed ink of the icon files. GTK and the shell recolour them; Qt shows them as they
# are, so they have to be readable on the dark theme.
INK = "#e8e8ea"
# Colours GTK gives a symbolic icon that reports a state, and the fixed ink for them.
STATES = {"success": "#32d74b", "warning": "#ffd60a", "error": "#ff453a"}
SOURCE_STROKE = 16
# Filled shapes up to this size are dots.
DOT_SIZE = 32
# Phosphor fills these by adding a tile or an arrowhead. On a badge the plain line
# symbol at a heavier weight is wanted instead.
LINE_SYMBOLS = re.compile(
    r"^(arrow(?!-fat).*|caret-.*|x|plus|minus|check|list.*|dots-.*|magnifying-glass.*|command|infinity"
    r"|text-.*|sort-.*|link.*|corners-.*|selection.*|pulse|power|wind|wave-.*|waveform|function"
    r"|asterisk|hash|at|sign-in|sign-out|shuffle|repeat.*|swap|trend-.*|crosshair.*|code|spinner.*"
    r"|funnel-simple|bluetooth.*|broadcast|fingerprint|git-branch|google-logo|math-operations"
    r"|sliders.*|line-segment.*|scan|crop|export|flip-.*|rainbow|cell-signal-.*|snowflake|clock-counter-clockwise|clock-clockwise|equals|percent)$"
)


def shapes(svg):
    for element in ElementTree.parse(svg).getroot().iter():
        tag = element.tag.rsplit("}", 1)[-1]
        if tag in {"svg", "g"} or (
            tag == "rect"
            and element.get("fill") == "none"
            and not element.get("stroke")
        ):
            continue
        yield element


class Phosphor:
    def __init__(self, source):
        self.source = source

    def outline(self, name, width=STROKE):
        parts = []
        for element in shapes(self.source / f"raw/regular/{name}.svg"):
            shape = from_element(element)
            if element.get("stroke", "none") != "none":
                parts.append(stroked(shape, width))
                if element.get("fill", "none") != "none":
                    parts.append(shape)
            else:
                # A dot, sized for the source's stroke.
                x0, y0, x1, y1 = shape.bounds
                factor = (
                    width / SOURCE_STROKE if max(x1 - x0, y1 - y0) <= DOT_SIZE else 1
                )
                cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
                parts.append(place(shape, factor, cx * (1 - factor), cy * (1 - factor)))
        return union(*parts)

    def filled(self, name):
        if LINE_SYMBOLS.match(name):
            return self.outline(name, HEAVY)
        # Fills use the even-odd holes of their own contours; keep them as drawn.
        parts = [
            from_element(element)
            for element in shapes(self.source / f"assets/fill/{name}-fill.svg")
        ]
        return union(*parts)


# Shapes that a symbol can be cut out of, with the size it has inside.
PLATES = {
    "tile": (rounded_rect(28, 28, 200, 200, 48), 0.6),
    "disc": (circle(BOX / 2, BOX / 2, 104), 0.56),
}
TURNS = {"right": 90, "down": 180, "left": 270}


class Library:
    def __init__(self, phosphor):
        self.phosphor = phosphor
        self.drawn = boxed_symbols(phosphor)
        self.cache = {}

    # (outline, filled) of a symbol expression: a name, modifiers after dots, and a
    # small second symbol in the corner after a plus, as in `folder+magnifying-glass`.
    def __call__(self, symbol):
        if symbol not in self.cache:
            base, _, badge = symbol.partition("+")
            name, *modifiers = base.split(".")
            pair = self.drawn.get(name) or (
                self.phosphor.outline(name),
                self.phosphor.filled(name),
            )
            for modifier in modifiers:
                if modifier == "slash":
                    pair = tuple(slashed(shape) for shape in pair)
                elif modifier == "fill":
                    pair = (pair[1], pair[1])
                elif modifier == "flip":
                    pair = tuple(mirrored(shape) for shape in pair)
                elif modifier in TURNS:
                    pair = tuple(turned(shape, TURNS[modifier]) for shape in pair)
                elif modifier in PLATES:
                    plate, scale = PLATES[modifier]
                    inner = self.phosphor.outline(name, HEAVY / scale)
                    pair = (knocked_out(plate, inner, scale),) * 2
                else:
                    raise ValueError(f"{symbol}: unknown modifier {modifier}")
            if badge:
                pair = tuple(
                    badged(shape, badge, self.phosphor.outline) for shape in pair
                )
            self.cache[symbol] = pair
        return self.cache[symbol]


def svg(data, view, state=None, backdrop=None):
    paint = f'class="{state}" fill="{STATES[state]}"' if state else f'fill="{INK}"'
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="{view}">'
        + (f'<path {paint} opacity="0.3" d="{backdrop}"/>' if backdrop else "")
        + f'<path {paint} d="{data}"/></svg>\n'
    )


# Paths and metadata for install_font.py.
def write_shell(library, table, output):
    glyphs = {}

    def add(name, shape):
        glyphs[name] = to_svg_data(shape, 3)

    for name, symbol in table["icons"].items():
        outline, filled = library(symbol)
        add(name, outline)
        add(f"{name}-filled", filled)
    for name, full in table["backdrops"].items():
        add(f"{name}-backdrop", library(full)[0])
        add(f"{name}-filled-backdrop", library(full)[1])
    output.write_text(json.dumps(glyphs) + "\n")


# (directory, name, symbol) of every icon in the theme.
def theme_icons(table):
    for context, icons in table["icons"].items():
        for name, symbol in icons.items():
            yield context, name, symbol
    # These list the names of each symbol instead of the symbol of each name.
    for context in ("applications", "toolkits"):
        for group in table[context].values():
            for symbol, names in group.items():
                for name in names:
                    yield context, name, symbol


# Symbolic icons under their freedesktop names. `backdrops` names the full symbol to
# show dimmed behind a lower level.
def write_theme(library, table, backdrops, output):
    margin = table["margin"]
    side = BOX - margin * 2
    view = f"{margin} {margin} {side} {side}"
    directional = set(table["directional"])
    seen = set()
    for context, name, expression in theme_icons(table):
        if name in seen:
            raise ValueError(f"{name}: listed twice")
        seen.add(name)
        symbol, _, state = expression.partition(":")
        shape = fitted(library(symbol)[0], margin)
        directory = output / context
        directory.mkdir(parents=True, exist_ok=True)
        path = directory / f"{name}-symbolic.svg"
        full = backdrops.get(symbol)
        backdrop = full and to_svg_data(fitted(library(full)[0], margin))
        path.write_text(svg(to_svg_data(shape), view, state, backdrop))
        # GTK takes the -rtl file where text runs from right to left.
        if symbol in directional:
            data = to_svg_data(mirrored(shape))
            path.with_stem(f"{path.stem}-rtl").write_text(svg(data, view, state))


def main():
    library = Library(Phosphor(Path(sys.argv[1])))
    output = Path(sys.argv[2])
    output.mkdir(parents=True, exist_ok=True)
    shell = tomllib.loads((HERE / "shell.toml").read_text())
    theme = tomllib.loads((HERE / "freedesktop.toml").read_text())
    write_shell(library, shell, output / "shell-glyphs.json")
    levels = {shell["icons"][name]: full for name, full in shell["backdrops"].items()}
    write_theme(library, theme, levels, output / "icons")


if __name__ == "__main__":
    main()
