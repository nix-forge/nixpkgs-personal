"""Draw the devices, the trash and the folder symbols of the icon theme.

usage: draw_objects.py <theme> <phosphor marks> <Nix logo of the base theme>

add_symbolic_icons.py links the coloured icons of the base theme. Among its devices
are vendor logos and hardware, and three drawing styles. This script puts one set of
its own in their place: plain silver, slate and folder-blue shapes, without a tile,
to sit next to the folders and documents. The line icons for 24 px and below stay,
except for the folders.

A base drawing serves many names. It is replaced under all of them, so the tables
only list drawings. A device drawing that is not listed stops the build.
"""

import re
import sys
from pathlib import Path

# Shared paint. Everything is lit from above, like the folders.
PAINT = """<defs>
<linearGradient id="silver" x2="0" y2="1"><stop stop-color="#f1f4f8"/><stop offset="1" stop-color="#b4beca"/></linearGradient>
<linearGradient id="steel" x2="0" y2="1"><stop stop-color="#a3aebb"/><stop offset="1" stop-color="#7f8b9a"/></linearGradient>
<linearGradient id="slate" x2="0" y2="1"><stop stop-color="#5a6575"/><stop offset="1" stop-color="#3a4350"/></linearGradient>
<linearGradient id="blue" x2="0" y2="1"><stop stop-color="#86d2f6"/><stop offset="1" stop-color="#4aaae8"/></linearGradient>
</defs>"""
SILVER = 'fill="url(#silver)"'
STEEL = 'fill="url(#steel)"'
SLATE = 'fill="url(#slate)"'
BLUE = 'fill="url(#blue)"'
WHITE = 'fill="#fff"'


# x, y, width, height, corner radius, paint
def box(*frame):
    x, y, width, height, radius, paint = frame
    return f'<rect x="{x}" y="{y}" width="{width}" height="{height}" rx="{radius}" {paint}/>'


def dot(x, y, radius, paint):
    return f'<circle cx="{x}" cy="{y}" r="{radius}" {paint}/>'


def shape(data, paint):
    return f'<path d="{data}" {paint}/>'


def line(data, width, color):
    return (
        f'<path d="{data}" fill="none" stroke="{color}" stroke-width="{width}"'
        ' stroke-linecap="round" stroke-linejoin="round"/>'
    )


def drive(y, height):
    middle = y + height / 2
    return (
        box(4, y, 56, height, 7, SILVER)
        + box(12, middle - 2, 20, 4, 2, STEEL)
        + dot(50, middle, 3, BLUE)
    )


# x, y, width, height, corner radius, width of the edge
def screen(*frame):
    x, y, width, height, radius, edge = frame
    return box(x, y, width, height, radius, SLATE) + box(
        x + edge, y + edge, width - 2 * edge, height - 2 * edge, radius - edge, BLUE
    )


def bin_body():
    grooves = "".join(
        line(f"M{x} 29l{lean} 21", 3, "#8a96a5")
        for x, lean in ((24, 1), (32, 0), (40, -1))
    )
    return (
        shape(
            "M13 20h38l-3 32.500a6.500 6.500 0 0 1-6.500 6H22.500a6.500 6.500 0 0 1-6.500-6Z",
            SILVER,
        )
        + grooves
    )


KEYS = "".join(
    box(9 + 7 * column, y, 4.5, 4.5, 1.2, STEEL)
    for y in (22, 29)
    for column in range(7)
)
PAD = "".join(dot(x, y, 3, SLATE) for x in (23, 32, 41) for y in (17, 27, 37))
LEDS = "".join(dot(x, 45, 2, BLUE) for x in (13, 20))
PINS = "".join(
    box(x, 9, 4, 46, 2, STEEL) + box(9, x, 46, 4, 2, STEEL) for x in (21, 30, 39)
)
CONTACTS = "".join(box(x, 10, 3.5, 9, 1.5, STEEL) for x in (21, 27, 33))

# 64-unit drawings that keep 4 units of air, like the folders.
OBJECTS = {
    "battery": line(
        "M12 20h36a5 5 0 0 1 5 5v14a5 5 0 0 1-5 5H12a5 5 0 0 1-5-5V25a5 5 0 0 1 5-5Z",
        4,
        "#c3ccd7",
    )
    + box(55.500, 27, 5, 10, 2.500, STEEL)
    + box(12, 25, 28, 14, 2.500, 'fill="#5fd08a"'),
    "camcorder": shape(
        "M43 28l11.500-7.500A3 3 0 0 1 59 23v18a3 3 0 0 1-4.500 2.500L43 36Z", STEEL
    )
    + box(4, 16, 41, 32, 8, SILVER)
    + dot(24, 32, 9, SLATE)
    + dot(24, 32, 5, BLUE),
    "camera": box(20, 10, 24, 14, 5, STEEL)
    + box(4, 16, 56, 39, 9, SILVER)
    + dot(32, 35.500, 13.500, SLATE)
    + dot(32, 35.500, 8.500, BLUE)
    + dot(52, 24, 2.500, STEEL),
    "chip": PINS + box(13, 13, 38, 38, 7, SLATE) + box(22, 22, 20, 20, 4, BLUE),
    "computer": box(27, 44, 10, 9, 0, STEEL)
    + box(18, 51, 28, 6, 3, SILVER)
    + screen(4, 7, 56, 39, 7, 3.500),
    "disc": f'<path fill-rule="evenodd" d="M32 4a28 28 0 1 0 0 56a28 28 0 1 0 0-56ZM32 27a5 5 0 1 1 0 10a5 5 0 1 1 0-10Z" {SILVER}/>'
    + shape(
        "M39.800 24.200L51.800 12.200A28 28 0 0 1 60 32H43A11 11 0 0 0 39.800 24.200ZM24.200 39.800L12.200 51.800A28 28 0 0 1 4 32H21A11 11 0 0 0 24.200 39.800Z",
        f'{BLUE} opacity=".45"',
    )
    + '<circle cx="32" cy="32" r="8" fill="none" stroke="#7f8b9a" stroke-width="6"/>',
    "drive": drive(18, 28),
    "drive-optical": box(4, 18, 56, 28, 7, SILVER)
    + box(11, 26, 42, 4, 2, SLATE)
    + dot(50, 38, 3, BLUE),
    "drives": drive(9, 22) + drive(34, 22),
    "drive-external": box(28, 44, 8, 16, 2.500, STEEL)
    + box(15, 4, 34, 46, 8, SILVER)
    + box(22, 13, 20, 4, 2, STEEL)
    + dot(32, 41, 3, BLUE),
    "ethernet": box(6, 8, 52, 48, 9, SILVER)
    + shape(
        "M16 45V29a2 2 0 0 1 2-2h4v-5a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v5h4a2 2 0 0 1 2 2v16a2 2 0 0 1-2 2H18a2 2 0 0 1-2-2Z",
        SLATE,
    )
    + "".join(box(x, 38, 3, 9, 1, BLUE) for x in (22, 27.500, 33, 38.500)),
    "floppy": shape(
        "M12 6h34l12 12v34a6 6 0 0 1-6 6H12a6 6 0 0 1-6-6V12a6 6 0 0 1 6-6Z", SLATE
    )
    + box(18, 6, 24, 16, 2, SILVER)
    + box(33, 9, 5, 10, 1.500, SLATE)
    + box(15, 32, 34, 26, 3, SILVER)
    + box(21, 39, 22, 3, 1.500, STEEL)
    + box(21, 46, 22, 3, 1.500, STEEL),
    "gamepad": shape(
        "M19 15h26a15 15 0 0 1 14.600 11.600l2.900 15.200a7.700 7.700 0 0 1-13.300 6.500L41.500 41h-19l-7.700 7.300a7.700 7.700 0 0 1-13.300-6.500l2.900-15.200A15 15 0 0 1 19 15Z",
        SILVER,
    )
    + line("M20 22v11M14.500 27.500h11", 4.500, "#4a5463")
    + dot(41, 31, 3, BLUE)
    + dot(47.500, 24, 3, BLUE),
    "globe": dot(32, 32, 28, BLUE)
    + '<g fill="none" stroke="#fff" stroke-width="3.500"><ellipse cx="32" cy="32" rx="12" ry="26.500"/><path d="M6.500 23h51M6.500 41h51"/></g>',
    "headphones": line("M11 40V32a21 21 0 0 1 42 0V40", 5, "#cdd5df")
    + box(5, 33, 15, 24, 6.500, BLUE)
    + box(44, 33, 15, 24, 6.500, BLUE),
    "headset": line("M11 38V28a21 21 0 0 1 42 0V38", 5, "#cdd5df")
    + line("M52 46v3a8 8 0 0 1-8 8H36", 3.500, "#93a0b0")
    + box(5, 28, 15, 22, 6.500, BLUE)
    + box(44, 28, 15, 22, 6.500, BLUE)
    + dot(34, 57, 4, STEEL),
    "keyboard": box(3, 15, 58, 34, 7, SILVER) + KEYS + box(16, 37, 32, 5, 1.500, STEEL),
    "laptop": screen(9, 11, 46, 34, 6, 3.500)
    + shape("M3 45h58v2.500a6 6 0 0 1-6 6H9a6 6 0 0 1-6-6Z", SILVER)
    + box(25, 45, 14, 3, 1.500, STEEL),
    "memory-card": shape(
        "M17 4h21a5 5 0 0 1 3.500 1.500l10 10A5 5 0 0 1 53 19v35a6 6 0 0 1-6 6H17a6 6 0 0 1-6-6V10a6 6 0 0 1 6-6Z",
        SILVER,
    )
    + CONTACTS
    + box(17, 32, 30, 21, 3.500, BLUE),
    "microphone": line(
        "M14 28v3a18 18 0 0 0 36 0v-3M32 49v8M22 58h20", 4.500, "#93a0b0"
    )
    + box(22, 4, 20, 37, 10, SILVER)
    + line("M29 14h6M29 21h6M29 28h6", 3, "#8a96a5"),
    "mouse": box(15, 4, 34, 56, 17, SILVER)
    + line("M15.500 27h33M32 5v6M32 22v5", 2, "#a3aebb")
    + box(29, 11, 6, 12, 3, BLUE),
    "keypad": box(12, 5, 40, 54, 8, SILVER) + PAD + box(20, 46, 24, 5, 2.500, BLUE),
    "phone": screen(16, 4, 32, 56, 8, 3) + box(27, 52, 10, 2.500, 1.250, WHITE),
    "player": box(12, 4, 40, 56, 9, SLATE)
    + box(17, 9, 30, 26, 4.500, BLUE)
    + shape("M29 16.500l9 5.500-9 5.500Z", WHITE)
    + "".join(dot(x, 47, 3.500, SILVER) for x in (21, 32, 43)),
    "printer": box(16, 5, 32, 22, 4, STEEL)
    + box(4, 19, 56, 29, 8, SILVER)
    + dot(51, 27, 2.500, BLUE)
    + box(14, 34, 36, 4, 2, SLATE)
    + shape("M17 36h30v19a4 4 0 0 1-4 4H21a4 4 0 0 1-4-4Z", WHITE)
    + box(23, 43, 18, 3, 1.500, STEEL)
    + box(23, 49.500, 12, 3, 1.500, STEEL),
    "remote": box(19, 3, 26, 58, 9, SILVER)
    + dot(32, 15, 6, BLUE)
    + "".join(dot(x, y, 2.700, SLATE) for x in (27, 37) for y in (29, 38, 47)),
    "router": line("M14 36V20M50 36V20", 4, "#93a0b0")
    + line("M25.500 23.500a9.200 9.200 0 0 1 13 0M20 17a17 17 0 0 1 24 0", 4, "#64bdf0")
    + dot(32, 30, 3, BLUE)
    + box(4, 35, 56, 20, 7, SILVER)
    + LEDS
    + box(32, 43, 20, 4, 2, STEEL),
    "scanner": shape(
        "M8.300 33.500L49 9.500a4 4 0 0 1 5.500 1.400l1 1.700a4 4 0 0 1-1.400 5.500L28 33.500Z",
        STEEL,
    )
    + box(4, 33, 56, 21, 7, SILVER)
    + box(11, 37, 42, 4.500, 2.250, BLUE)
    + dot(50, 47.500, 2.500, SLATE),
    "server": "".join(
        box(8, y, 48, 16, 5, SILVER)
        + dot(47, y + 8, 2.700, BLUE)
        + box(15, y + 6, 16, 4, 2, STEEL)
        for y in (5, 24, 43)
    ),
    "speaker": box(12, 4, 40, 56, 9, SILVER)
    + dot(32, 17, 5.500, SLATE)
    + dot(32, 40, 13, SLATE)
    + dot(32, 40, 5.500, BLUE),
    "tablet": screen(9, 4, 46, 56, 8, 3.500) + box(26, 51.500, 12, 2.500, 1.250, WHITE),
    "touchpad": box(4, 10, 56, 44, 8, SILVER)
    + line("M5 41h54M32 41v12", 2.500, "#a3aebb"),
    "trash": bin_body()
    + box(23, 5, 18, 12, 4.500, STEEL)
    + box(8, 11, 48, 8, 4, SILVER),
    "trash-full": '<g transform="rotate(-14 24 18)">'
    + box(15, 5, 17, 24, 2.500, WHITE)
    + "</g>"
    + '<g transform="rotate(16 41 16)">'
    + box(33, 6, 15, 24, 2.500, BLUE)
    + "</g>"
    + box(25, 9, 15, 20, 2.500, 'fill="#dfe5ec"')
    + bin_body(),
    "tv": line("M20 48l-4 8M44 48l4 8", 4, "#93a0b0")
    + screen(3, 9, 58, 41, 7, 3.500)
    + shape("M27.500 22l12.500 7.500-12.500 7.500Z", WHITE),
    "usb-stick": box(22, 4, 20, 20, 3, STEEL)
    + box(26.500, 10, 4, 5, 1, SLATE)
    + box(33.500, 10, 4, 5, 1, SLATE)
    + box(16, 20, 32, 40, 8, SILVER)
    + dot(32, 49, 3, BLUE),
    "webcam": box(28, 42, 8, 12, 0, STEEL)
    + box(16, 52, 32, 7, 3.500, SILVER)
    + dot(32, 25, 21, SILVER)
    + dot(32, 25, 12, SLATE)
    + dot(32, 25, 6.500, BLUE),
}

# Base drawing -> drawing above. Bluetooth keeps the application's tile.
DEVICES = {
    "audio-card": "speaker",
    "audio-headphones": "headphones",
    "audio-input-microphone": "microphone",
    "audio-speakers": "speaker",
    "auth-sim": "memory-card",
    "battery": "battery",
    "camera-photo": "camera",
    "camera-video": "camcorder",
    "camera-web": "webcam",
    "computer": "computer",
    "computer-laptop": "laptop",
    "cpu": "chip",
    "device-harddisk-usb": "drive-external",
    "drive-harddisk": "drive",
    "drive-harddisk-root": "drive",
    "drive-multidisk": "drives",
    "drive-multipartition": "drive",
    "drive-optical": "drive-optical",
    "drive-partition": "drive",
    "drive-removable-media": "drive-external",
    "gnome-dev-media-cf": "memory-card",
    "gnome-dev-media-ms": "memory-card",
    "gnome-dev-media-sdmmc": "memory-card",
    "gnome-dev-media-sm": "memory-card",
    "gnome-dev-printer-new": "printer",
    "input-dialpad": "keypad",
    "input-gaming": "gamepad",
    "input-keyboard": "keyboard",
    "input-mouse": "mouse",
    "input-touchpad": "touchpad",
    "input-touchscreen": "tablet",
    "input-tvremote": "remote",
    "media-cdr": "disc",
    "media-cdrom-audio": "disc",
    "media-dvd": "disc",
    "media-optical": "disc",
    "media-write-cd": "disc",
    "media-write-dvd": "disc",
    "memory": "chip",
    "multimedia-player": "player",
    "network-card": "chip",
    "network-modem": "router",
    "network-rj11-female": "ethernet",
    "network-rj45-female": "ethernet",
    "network-wireless": "router",
    "network_fs": "globe",
    "phone": "phone",
    "phone-apple-iphone": "phone",
    "printer": "printer",
    "scanner": "scanner",
    "tablet": "tablet",
    "video-television": "tv",
}
# Names that the base theme shows by a more general drawing, or not at all.
NAMES = {
    "audio-headset": "headset",
    "battery-ups": "battery",
    "drive-harddisk-usb": "drive-external",
    "drive-removable-media-usb-pendrive": "usb-stick",
    "media-flash-memory-stick": "memory-card",
    "media-floppy": "floppy",
    "network-wired": "ethernet",
    "uninterruptible-power-supply": "battery",
}
PLACES = {
    "network-server": "server",
    "user-trash": "trash",
    "user-trash-full": "trash-full",
}

# Base folder -> Phosphor symbol pressed into the plain folder. The base theme mixes
# outlines and solid symbols, and its templates folder shows a vendor's store logo.
FOLDERS = {
    "folder-activities": "squares-four",
    "folder-book": "book",
    "folder-bookmark": "bookmark-simple",
    "folder-build": "gear-six",
    "folder-chart": "chart-bar",
    "folder-cloud": "cloud",
    "folder-code": "code",
    "folder-database": "database",
    "folder-design": "compass-tool",
    "folder-development": "code",
    "folder-documents": "file-text",
    "folder-download": "arrow-circle-down",
    "folder-drawing": "pen-nib",
    "folder-games": "game-controller",
    "folder-git": "git-branch",
    "folder-github": "github-logo",
    "folder-html": "globe",
    "folder-images": "image",
    "folder-library": "books",
    "folder-locked": "lock-simple",
    "folder-log": "list-bullets",
    "folder-mail": "envelope",
    "folder-music": "music-notes",
    "folder-notes": "notebook",
    "folder-paint": "paint-brush",
    "folder-presentation": "presentation-chart",
    "folder-print": "printer",
    "folder-projects": "kanban",
    "folder-public": "share-network",
    "folder-script": "terminal",
    "folder-steam": "steam-logo",
    "folder-table": "table",
    "folder-tar": "archive",
    "folder-temp": "clock-counter-clockwise",
    "folder-templates": "file-dashed",
    "folder-unlocked": "lock-simple-open",
    "folder-videos": "film-strip",
    "folder-wine": "wine",
    "user-desktop": "desktop",
    "user-home": "house",
}
SMALL_SIZES = (16, 22, 24)
# A remote place is a cloud among the symbolic icons as well.
FOLDER_NAMES = {"folder-remote": "cloud", "folder-gdrive": "cloud"}


# File types whose current names the base theme does not know: new name -> its own.
FILE_NAMES = {
    "application-x-tiled-tsx": "text-x-typescript",
    "application-yaml": "application-x-yaml",
    "text-org": "text-richtext",
    "text-x-dockerfile": "text-dockerfile",
    "text-x-rst": "text-richtext",
}


def object_svg(name):
    drawing = re.sub(r"(\.\d*?)0+(?=\D)", lambda m: m[1].rstrip("."), OBJECTS[name])
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64">'
        f"{PAINT}{drawing}</svg>\n"
    )


def folder_svg(plain, symbol):
    paths = re.findall(r"<path[^>]*/>", symbol.read_text(encoding="utf-8"))
    pressed = (
        '<g fill="#000" fill-opacity=".24" transform="translate(18.5 22.5) scale(.10547)">'
        + "".join(paths)
        + "</g>"
    )
    return plain.replace("</svg>", pressed + "</svg>")


def page_svg(blank, drawing, transform):
    paths = "".join(re.findall(r"<path[^>]*/>", drawing))
    return blank.replace("</svg>", f'<g transform="{transform}">{paths}</g></svg>')


# Write every drawing once, in the theme's own directory outside the index.
def write_drawings(theme, symbols, nix):
    def read(path):
        return path.read_text(encoding="utf-8")

    plain = read(theme / "places/scalable/folder.svg")
    blank = read(theme / "mimetypes/scalable/application-blank.svg")
    flake = "".join(
        path
        for path in re.findall(r"<path[^>]*/>", read(nix))
        if "#7ebae4" in path or "#5277c3" in path
    )
    brackets = read(symbols / "brackets-square.svg").replace(
        "<path", '<path fill="#9c4221"'
    )
    drawings = {name: object_svg(name) for name in OBJECTS}
    drawings["folder"] = plain
    drawings |= {
        f"folder-{symbol}": folder_svg(plain, symbols / f"{symbol}.svg")
        for symbol in {*FOLDERS.values(), *FOLDER_NAMES.values()}
    }
    # Pages for the source files of this system that the base theme lacks.
    drawings |= {
        "text-x-nix": page_svg(blank, flake, "translate(12.8 17.2) scale(.6)"),
        "application-toml": page_svg(blank, brackets, "translate(18 22) scale(.109)"),
    }
    (theme / "objects").mkdir()
    for name, drawing in drawings.items():
        (theme / f"objects/{name}.svg").write_text(drawing, encoding="utf-8")


def put(icon, name):
    icon.unlink(missing_ok=True)
    icon.symlink_to(Path("../../objects") / f"{name}.svg")


def replace_devices(directory):
    devices = directory / "scalable"
    icons = {icon: icon.resolve().stem for icon in devices.iterdir()}
    # The theme's Bluetooth tile has all these names already.
    tiles = {icon for icon, base in icons.items() if base == "bluetooth"}
    if unknown := {icons[icon] for icon in icons.keys() - tiles} ^ DEVICES.keys():
        raise ValueError(f"Devices differ from the base theme: {sorted(unknown)}")
    for icon, base in icons.items():
        if icon in tiles:
            icon.unlink()
        else:
            put(icon, DEVICES[base])
    for name, drawing in NAMES.items():
        put(devices / f"{name}.svg", drawing)
    # The same names in outline, which would win at 32 px.
    for icon in list((directory / "32").iterdir()):
        if (devices / icon.name).exists():
            icon.unlink()


def replace_files(files):
    for name in ("text-x-nix", "application-toml"):
        put(files / f"{name}.svg", name)
    for name, known in FILE_NAMES.items():
        icon = files / f"{name}.svg"
        icon.unlink(missing_ok=True)
        icon.symlink_to((files / f"{known}.svg").resolve(strict=True))


def replace_places(directory):
    for icon in list((directory / "scalable").iterdir()):
        base = icon.resolve().stem
        if base in PLACES:
            put(icon, PLACES[base])
        elif symbol := FOLDER_NAMES.get(icon.stem) or FOLDERS.get(base):
            put(icon, f"folder-{symbol}")
    # Coloured folders in the rows of a file list too, where the outline of the base
    # theme reads as a button. The pressed symbol would be a smudge at this size.
    for size in SMALL_SIZES:
        small = directory / f"{size}"
        # A file list asks for the MIME type of a directory first.
        for icon in [small / "inode-directory.svg", *small.glob("folder*")]:
            if (directory / "scalable" / icon.name).exists():
                put(icon, "folder")


def main():
    theme, symbols, nix = map(Path, sys.argv[1:])
    write_drawings(theme, symbols, nix)
    for scale in ("", "@2x"):
        replace_devices(theme / f"devices{scale}")
        replace_files(theme / f"mimetypes{scale}/scalable")
        replace_places(theme / f"places{scale}")


if __name__ == "__main__":
    main()
