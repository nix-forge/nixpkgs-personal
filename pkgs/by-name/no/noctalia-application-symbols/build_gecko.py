"""Build a user style sheet that gives Firefox or Zen the desktop's symbols.

usage: build_gecko.py <phosphor core source> <output directory> <unpacked omni.ja>...

The browser's own style sheets already say which icon belongs where. This copies
those rules as they are and changes only the picture, for the icon files listed in
gecko.toml. So the selectors always belong to the installed version, and an icon
that a new version adds keeps its own artwork until the table names it.
"""

import re
import sys
import tomllib
from pathlib import Path
from posixpath import dirname, join, normpath

from geometry import BOX, fitted, to_svg_data
from symbols import Symbols

HERE = Path(__file__).parent
WINDOW = "chrome://browser/content/browser.xhtml"
PACKAGES = {"browser", "global", "mozapps"}
# Units trimmed from each side of the box, as in the desktop's icon theme.
MARGIN = 10
# For the few places where the browser gives an icon no colour.
FALLBACK = "#8f8f98"

STRING = r""""(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'"""
URL = re.compile(r"""url\(\s*["']?([^"')]+)["']?\s*\)""")
NOTICE = (
    "/* Rules of the browser's own style sheets, https://mozilla.org/MPL/2.0/, "
    "with other pictures. */"
)
# Large pictures, which can share a file name with an icon.
DRAWING = re.compile(r"/(illustrations|logos)/")
ICON_PROPERTY = re.compile(r"list-style-image|content|background(-image)?|--[\w-]+")


class Browser:
    """Files of the unpacked omni.ja archives by their chrome:// address."""

    def __init__(self, *directories):
        self.roots: dict[tuple[str, str], Path] = {}
        for directory in directories:
            manifest = (directory / "chrome/chrome.manifest").read_text()
            for entry in manifest.splitlines():
                kind, *fields = entry.split()
                if kind in {"content", "skin"}:
                    # A skin has its name between the package and the path.
                    path = fields[1 if kind == "content" else 2]
                    self.roots.setdefault(
                        (fields[0], kind), directory / "chrome" / path
                    )

    def read(self, address):
        package, kind, path = address.removeprefix("chrome://").split("/", 2)
        root = self.roots.get((package, kind))
        file = root and root / (path or f"{package}.css")
        return file.read_text() if file and file.is_file() else None

    def icons(self):
        for (package, kind), root in self.roots.items():
            for file in sorted(root.rglob("*.svg")) if package in PACKAGES else ():
                yield f"chrome://{package}/{kind}/{file.relative_to(root)}"


# Nested (selector, children) pairs, with declarations as plain strings.
def parse(text):
    text = re.sub(
        rf"({STRING})|/\*.*?\*/", lambda match: match[1] or " ", text, flags=re.DOTALL
    )
    root = []
    stack, pending = [root], ""
    pieces = rf"{STRING}|url\([^)\"']*\)|[{{}};]|[^{{}};\"'u]+|."
    for piece in re.findall(pieces, text, flags=re.DOTALL):
        if piece == "{":
            children = []
            stack[-1].append((" ".join(pending.split()), children))
            stack.append(children)
        elif piece in "};":
            if pending.strip():
                stack[-1].append(" ".join(pending.split()))
            if piece == "}":
                stack.pop()
        else:
            pending += piece
            continue
        pending = ""
    return root


# Every rule of a sheet and of those it imports: (enclosing selectors, property, value).
def rules(browser, address):
    text = browser.read(address)
    if text is None:
        return

    def walk(nodes, context):
        for node in nodes:
            if not isinstance(node, str):
                if not node[0].startswith("@keyframes"):
                    yield from walk(node[1], (*context, node[0]))
            elif node.startswith("@import"):
                target = re.search(r"""["'(]+([^"')]+)""", node)
                if target is None:
                    raise ValueError(f"{address}: unreadable import: {node}")
                yield from rules(browser, resolve(address, target[1]))
            elif ":" in node:
                name, value = node.split(":", 1)
                value = URL.sub(
                    lambda match: f'url("{resolve(address, match[1])}")', value
                )
                yield context, name.strip(), value.strip()

    yield from walk(parse(text), ())


def resolve(base, address):
    if re.match(r"[a-z-]+:|#", address):
        return address
    scheme, path = base.split("://")
    return f"{scheme}://{normpath(join(dirname(path), address))}"


# The last part of every selector in a list: the elements a rule is about.
def targets(selector):
    parts, depth, start = [], 0, 0
    for index, letter in enumerate(selector):
        depth += (letter in "([") - (letter in ")]")
        if not depth and letter == ",":
            parts.append(selector[start:index])
            start = index + 1
        elif not depth and letter in " >+~":
            # Only the text after the last combinator counts.
            start = index + 1 if selector[start:index].strip() else start
    return [*parts, selector[start:]]


# Ids and classes of the element a rule is about.
def subjects(context):
    selectors = [part for part in context if not part.startswith("@")]
    found = set()
    for selector in reversed(selectors):
        nested = False
        for target in targets(selector):
            found |= set(re.findall(r"[#.][A-Za-z][\w-]*", target))
            nested |= "&" in target or not found
        if not nested:
            break
    return found


# The browser's own size for an icon; the drawing scales to it.
def size_of(browser, address):
    text = browser.read(address) if address.startswith("chrome:") else None
    found = [
        re.search(rf'<svg[^>]*\s{side}="([\d.]+)', text or "")
        for side in ("width", "height")
    ]
    sizes = tuple(match[1] for match in found if match)
    if len(sizes) == len(found):
        return sizes
    return ("12", "12") if "-12" in address else ("16", "16")


class Pictures:
    def __init__(self, source, table, browser, output):
        self.symbols = Symbols(source)
        self.browser, self.output = browser, output
        self.by_file, self.used = {}, set()
        for symbol, files in table["icons"].items():
            for file in files.split():
                if file in self.by_file:
                    raise ValueError(f"{file}: both {self.by_file[file]} and {symbol}")
                self.by_file[file] = symbol

    # The replacement for an icon, or None.
    def __call__(self, address):
        if not re.match(r"(chrome|resource)://", address) or DRAWING.search(address):
            return None
        parts = address.split("/")
        # A name with its directory is more exact than the name alone.
        for file in ("/".join(parts[-2:]), parts[-1]):
            if symbol := self.by_file.get(file):
                self.used.add(file)
                return self.draw(symbol, size_of(self.browser, address))
        return None

    def draw(self, symbol, size):
        width, height = size
        path = self.output / f"icons/{symbol}-{width}x{height}.svg"
        if not path.exists():
            side = BOX - MARGIN * 2
            data = to_svg_data(fitted(self.symbols(symbol)[0], MARGIN))
            path.write_text(
                f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}"'
                f' viewBox="{MARGIN} {MARGIN} {side} {side}"><path fill="context-fill {FALLBACK}"'
                f' fill-opacity="context-fill-opacity" d="{data}"/></svg>\n'
            )
        return path.resolve().as_uri()


# The value with the desktop's pictures, or None if it names none of them.
def replaced(value, pictures):
    changed = False

    def swap(match):
        nonlocal changed
        path = pictures(match[1])
        changed |= path is not None
        # Absolute: a relative address in a variable is read where the variable is used.
        return f'url("{path or match[1]}")'

    value = URL.sub(swap, value)
    return value if changed else None


# (enclosing selectors, property, value, was important) of the rules to write.
def selected(everything, pictures, keep):
    chosen, touched = [], set()
    for context, declared, text in everything:
        if not ICON_PROPERTY.fullmatch(declared) or subjects(context) & keep:
            continue
        name = declared
        important = text.endswith("!important")
        value = text.removesuffix("!important").strip()
        if name == "background":
            # Keep the position and size that the shorthand sets.
            name = "background-image"
            image = URL.search(value)
            if not image and re.search(r"var\(|gradient\(", value):
                continue
            value = image[0] if image else "none"
        picture = replaced(value, pictures)
        chosen.append((context, name, picture, value, important))
        if picture:
            touched |= {(subject, name) for subject in subjects(context)}
    for context, name, picture, value, important in chosen:
        # A rule that picks another picture for the same element keeps its rank.
        rival = (name != "content" or "url(" in value) and any(
            (s, name) in touched for s in subjects(context)
        )
        if picture or rival:
            yield context, name, picture or value, important


def write_sheet(rows, addresses, pictures, path):
    # Everything here is important, so what the browser itself marks so needs another
    # way to win: an id that no element has, three times. (Gecko does not reverse the
    # order of layers for important rules of a user sheet.) Nesting cannot name a
    # pseudo-element; those rules only come last.
    first, last = [], []
    for context, name, value, important in rows:
        text = f"{name}: {value} !important;"
        if important and "::" not in context[-1]:
            text = f"&:not(#no#no#no) {{ {text} }}"
        for selector in reversed(context):
            text = f"{selector} {{ {text} }}"
        (last if important else first).append(text)
    # Icons that a script or an attribute sets.
    first.extend(
        f':is(img, image)[src="{address}"] {{ content: url("{picture}") !important; }}'
        for address in addresses
        if (picture := pictures(address))
    )
    lines = [
        NOTICE,
        "@namespace html url(http://www.w3.org/1999/xhtml);",
        *first,
        *last,
    ]
    path.write_text("\n".join(dict.fromkeys(lines)) + "\n")
    return len(lines)


def main():
    source, output, *directories = map(Path, sys.argv[1:])
    browser = Browser(*directories)
    (output / "icons").mkdir(parents=True, exist_ok=True)
    table = tomllib.loads((HERE / "gecko.toml").read_text())
    pictures = Pictures(source, table, browser, output)
    window = browser.read(WINDOW)
    sheets = dict.fromkeys(re.findall(r'href="(chrome://[^"]+)"', window))
    everything = [rule for sheet in sheets for rule in rules(browser, sheet)]
    rows = list(selected(everything, pictures, set(table["keep"])))
    count = write_sheet(rows, browser.icons(), pictures, output / "icons.css")
    unused = " ".join(sorted(set(pictures.by_file) - pictures.used))
    sys.stderr.write(f"{count} rules; not in this browser: {unused}\n")


if __name__ == "__main__":
    main()
