"""Build GNOME Resources' symbolic icons from the desktop's symbols.

usage: build_resources.py <phosphor core source> <output directory>
"""

import sys
import tomllib
from pathlib import Path

from build_symbols import svg
from geometry import BOX, fitted, to_svg_data
from symbols import Symbols

# Units trimmed from each side of the box, as in the desktop's icon theme.
MARGIN = 10


def main():
    symbols = Symbols(Path(sys.argv[1]))
    output = Path(sys.argv[2])
    output.mkdir(parents=True)
    side = BOX - MARGIN * 2
    view = f"{MARGIN} {MARGIN} {side} {side}"
    names = tomllib.loads(Path(__file__).with_name("resources.toml").read_text())
    for name, symbol in names.items():
        data = to_svg_data(fitted(symbols(symbol)[0], MARGIN))
        (output / f"{name}-symbolic.svg").write_text(svg(data, view))


if __name__ == "__main__":
    main()
