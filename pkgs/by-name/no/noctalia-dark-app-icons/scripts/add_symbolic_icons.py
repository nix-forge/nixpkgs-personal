"""Add a set of symbolic icons to the installed theme.

usage: add_symbolic_icons.py <theme> <symbolic icons> <base theme>

GTK looks through one theme at a time, and file managers offer it names such as
`folder` and `folder-symbolic` together. The outline would win over the coloured
folder of an inherited theme, so the coloured folders, file types and devices of
the base theme are linked into this theme next to the symbols.

Qt programs and older GTK ones ask for plain names, such as `edit-copy`, and show the
file as it is. Actions and states are therefore also installed without `-symbolic`.
"""

import configparser
import shutil
import sys
from pathlib import Path

COLOURED = ("devices", "mimetypes", "places")
CONTEXTS = {
    "actions": "Actions",
    "applications": "Applications",
    "categories": "Categories",
    "devices": "Devices",
    "legacy": "Legacy",
    "mimetypes": "MimeTypes",
    "places": "Places",
    "status": "Status",
    "toolkits": "Actions",
    "ui": "UI",
}
PLAIN = ("actions", "status", "toolkits", "ui")
# States of a coloured folder or trash can.
KEEP_COLOURED = {"folder-open", "folder-visiting", "user-trash-full"}
# The largest fixed size of the base theme. Those are line drawings; the pictures are
# scalable.
SMALL = 32
# The ink of the symbols.
INK = "#e8e8ea"
# Message boxes tell these apart by colour.
PLAIN_INKS = {"dialog-error": "#ff453a", "dialog-warning": "#ffd60a"}


def read_index(theme):
    index = configparser.ConfigParser(interpolation=None)
    # Keep the case of the keys.
    index.optionxform = lambda optionstr: optionstr
    index.read(theme / "index.theme")
    return index


def plain_icon(symbol):
    ink = PLAIN_INKS.get(symbol.stem.removesuffix("-symbolic"), INK)
    return symbol.read_text().replace(INK, ink)


# Link one size of the base theme's devices, file types or places. At the small sizes
# the symbols take the place of the drawings they cover.
def link_coloured(source, target, small, symbols, plain):
    target.mkdir(parents=True)
    # The base theme keeps some symbols of its own among these.
    for icon in source.iterdir():
        name = icon.stem
        if name.endswith("-symbolic") or name in plain:
            continue
        if small and name in symbols:
            (target / f"{name}.svg").write_text(plain_icon(symbols[name]))
        else:
            (target / icon.name).symlink_to(icon.resolve())


def main():
    theme, symbols, base = map(Path, sys.argv[1:])
    index = read_index(theme)
    base_index = read_index(base)

    by_context = {
        source.name: {
            icon.stem.removesuffix("-symbolic"): icon
            for icon in source.glob("*-symbolic.svg")
        }
        for source in sorted(symbols.iterdir())
    }
    by_name = {
        name: icon for icons in by_context.values() for name, icon in icons.items()
    }
    plain = {name for context in PLAIN for name in by_context[context]} - KEEP_COLOURED

    for key in ("Directories", "ScaledDirectories"):
        added = []
        for name in base_index["Icon Theme"].get(key, "").split(","):
            if not name.startswith(COLOURED) or name.endswith("symbolic"):
                continue
            small = base_index.getint(name, "Size") <= SMALL
            link_coloured(base / name, theme / name, small, by_name, plain)
            index[name] = base_index[name]
            added.append(name)
        if key == "Directories":
            for context, icons in by_context.items():
                name = f"symbolic/{context}"
                (theme / name).mkdir(parents=True)
                for icon in (symbols / context).iterdir():
                    shutil.copyfile(icon, theme / name / icon.name)
                if context in PLAIN:
                    for icon_name in icons.keys() - KEEP_COLOURED:
                        path = theme / name / f"{icon_name}.svg"
                        path.write_text(plain_icon(icons[icon_name]))
                index[name] = {
                    "Size": "16",
                    "MinSize": "8",
                    "MaxSize": "512",
                    "Type": "Scalable",
                    "Context": CONTEXTS[context],
                }
                added.append(name)
        present = index["Icon Theme"].get(key)
        if added:
            index["Icon Theme"][key] = ",".join([present, *added] if present else added)

    with (theme / "index.theme").open("w") as file:
        index.write(file, space_around_delimiters=False)


if __name__ == "__main__":
    main()
