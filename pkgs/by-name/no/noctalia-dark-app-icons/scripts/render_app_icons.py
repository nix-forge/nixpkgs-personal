"""Compose vector application marks over a common dark tile."""

import json
import math
import re
import subprocess  # ruff: ignore[suspicious-subprocess-import]
from argparse import ArgumentParser
from base64 import b64encode
from dataclasses import dataclass
from io import BytesIO
from pathlib import Path

# The standard library constructs and serializes XML. defusedxml parses inputs.
from xml.etree.ElementTree import (  # ruff: ignore[suspicious-xml-etree-import]
    Element,
    ElementTree,
    SubElement,
    register_namespace,
    tostring,
)

from defusedxml.ElementTree import parse
from PIL import Image

SVG = "http://www.w3.org/2000/svg"
XLINK = "http://www.w3.org/1999/xlink"
NAMESPACES = {"s": SVG}
# Share of its square that a rounded tile covers; marks cover much less.
TILE_COVERAGE = 0.92
TILE = (
    "M143 32h226c79 0 111 32 111 111v226c0 79-32 111-111 111H143"
    "c-79 0-111-32-111-111V143C32 64 64 32 143 32Z"
)
# Optical size. A mark that fills its own bounds takes MARK_SIZE of the 448-unit
# tile face, measured as the geometric mean of its sides. Open marks weigh less, so
# they grow as their ink thins out to THIN, and no side may exceed MARK_LIMIT.
FACE = 448
MARK_SIZE = 0.645
MARK_LIMIT = 0.76
THIN = 0.4
THIN_GROWTH = 0.1
# Alpha from which a pixel counts as part of a mark: shadows do not.
SOLID = 128
# Pixels across a mark's drawing when its bounds are measured.
MEASURE = 1024

# Desktop entries, Wayland IDs and X11 classes can name the same application
# differently. Install the aliases in the theme so all lookup clients agree.
APP_ALIASES = {
    "bitwarden": ("com.bitwarden.desktop",),
    "blueman": (
        "blueman-adapters",
        "blueman-device",
        "blueman-manager",
        "bluetooth",
        "network-bluetooth",
    ),
    "dev.vencord.Vesktop": ("Vesktop", "vesktop", "dev.vencord.vesktop"),
    "feishin": ("org.jeffvli.feishin",),
    "gnome-color-manager": ("org.gnome.ColorProfileViewer",),
    "org.gnome.Calculator": ("accessories-calculator",),
    "applications-internet": ("web-browser",),
    "applications-utilities": ("applications-accessories",),
    "chromium": ("chromium-browser",),
    "gtk3-demo": ("gtk3-widget-factory", "org.gtk.Demo4", "org.gtk.WidgetFactory4"),
    "ibus-setup": ("ibus",),
    "org.pulseaudio.pavucontrol": ("multimedia-volume-control",),
    "system-software-install": ("system-software-update",),
    "org.gnome.Epiphany": ("org.gnome.Shell.CaptivePortal",),
    "org.gnome.Evolution-alarm-notify": ("appointment-soon",),
    "org.gnome.Extensions": (
        "org.gnome.BrowserConnector",
        "org.gnome.Shell.Extensions",
    ),
    "org.gnome.Resources": (
        "gnome-system-monitor",
        "gnome-system-monitor-kde",
        "org.gnome.SystemMonitor",
    ),
    "org.gnome.Yelp": ("help-browser", "system-help"),
    "preferences-system": ("noctalia-settings", "org.gnome.Settings"),
    "signal-desktop": ("signal",),
    "spotify-client": ("spotify",),
    "satty": ("com.gabm.satty",),
    "visual-studio-code": ("Code", "code", "vscode"),
    "utilities-terminal": ("org.gnome.Terminal",),
    "xterm": ("xterm-color_48x48",),
    "zen-browser": ("zen-beta", "zen-beta-private"),
}


@dataclass(frozen=True)
class Icon:
    name: str
    file: Path
    # The parts of the drawing that make the mark. Without any, all of it.
    layers: tuple[str, ...] = ()
    tint: str = "#a0a0a0"
    recolor: tuple[tuple[str, str, str], ...] = ()
    # Paint for marks whose shapes carry no fill of their own.
    ink: str | None = None


# Applications whose own artwork is a full tile or a light sheet, shown by a symbol
# in one colour: application -> (symbol in marks/phosphor, colour).
SYMBOL_ICONS = {
    "application-x-executable": ("app-window", "#b4b8c0"),
    "applications-system": ("stack", "#c3c7cf"),
    "ca.desrt.dconf-editor": ("tree-structure", "#8fb4dc"),
    "cloud-storage": ("cloud", "#6cc5ff"),
    "com.saivert.pwvucontrol": ("sliders-horizontal", "#ffc247"),
    "gnome-color-manager": ("swatches", "#ff8fc7"),
    "gtk3-demo": ("cube", "#6cb6ff"),
    "ibus-setup": ("translate", "#5cb8ff"),
    "iwgtk": ("wifi-high", "#5ea9ff"),
    "kvantum": ("paint-brush-broad", "#b79bff"),
    "nvidia-settings": ("graphics-card", "#8ed04f"),
    "orca": ("person-arms-spread", "#5cb8ff"),
    "org.gnome.Characters": ("at", "#e4e7ec"),
    "org.gnome.Connections": ("screencast", "#5cb8ff"),
    "org.gnome.DiskUtility": ("hard-drive", "#c3c7cf"),
    "org.gnome.Epiphany": ("compass", "#4fb0ff"),
    "org.gnome.Evolution-alarm-notify": ("bell-ringing", "#ffb547"),
    "org.gnome.Extensions": ("puzzle-piece", "#6fd68a"),
    "org.gnome.FileRoller": ("archive", "#e0b27a"),
    "org.gnome.Logs": ("list-magnifying-glass", "#a9b7c9"),
    "org.gnome.Loupe": ("image", "#a98bff"),
    "org.gnome.Maps": ("map-trifold", "#63cf7d"),
    "org.gnome.Music": ("music-notes", "#ff6482"),
    "org.gnome.NautilusPreviewer": ("eye", "#74cdff"),
    "org.gnome.Resources": ("pulse", "#5fd08a"),
    "org.gnome.Showtime": ("film-strip", "#ff9a52"),
    "org.gnome.SimpleScan": ("scan", "#5fd0c5"),
    "org.gnome.Snapshot": ("camera", "#b9c6ff"),
    "org.gnome.Tecla": ("keyboard", "#c3c7cf"),
    "org.gnome.TextEditor": ("note-pencil", "#ffcf4f"),
    "org.gnome.Tour": ("signpost", "#4fd1c0"),
    "org.gnome.Yelp": ("lifebuoy", "#ff8a7d"),
    "org.gnome.clocks": ("clock", "#e4e7ec"),
    "org.gnome.font-viewer": ("text-aa", "#d0a8ff"),
    "org.gnome.seahorse.Application": ("key", "#e9c46a"),
    "org.pulseaudio.pavucontrol": ("speaker-high", "#a99bff"),
    "org.rncbc.qpwgraph": ("flow-arrow", "#c3b2ff"),
    "preferences-desktop-theme": ("palette", "#7fb8ff"),
    "preferences-desktop-wallpaper": ("mountains", "#6cc5ff"),
    "qv4l2": ("webcam", "#63d0c4"),
    "qvidcap": ("video-camera", "#63d0c4"),
    "rygel": ("broadcast", "#ff7b70"),
    "system-software-install": ("arrow-circle-down", "#4fb0ff"),
    "utilities-terminal": ("terminal-window", "#d5d9e0"),
    "virt-manager": ("computer-tower", "#ff8a7d"),
    "virt-viewer": ("monitor-play", "#74cdff"),
    "wine": ("wine", "#ea5b7d"),
    "xterm": ("terminal-window", "#7fd67f"),
    # Menu categories, also used by launchers that have no icon of their own.
    "applications-development": ("code", "#6cb6ff"),
    "applications-education": ("graduation-cap", "#6fd68a"),
    "applications-engineering": ("wrench", "#a9b7c9"),
    "applications-games": ("game-controller", "#b79bff"),
    "applications-graphics": ("paint-brush", "#ff9a52"),
    "applications-internet": ("globe", "#4fb0ff"),
    "applications-multimedia": ("music-notes", "#ff6482"),
    "applications-office": ("paperclip", "#ffcf4f"),
    "applications-other": ("dots-three-circle", "#b4b8c0"),
    "applications-science": ("flask", "#5fd0c5"),
    "applications-utilities": ("toolbox", "#ff8a7d"),
}

# Tray symbols: name -> a file in marks/brands, or the application whose mark is
# drawn. The shell looks for the icon name of the desktop entry with `-symbolic`, and
# that also replaces applications which send pixels. The OBS names carry its state.
# Handy is left out: its own pixels are one-colour symbols that show its state.
TRAY_SYMBOLS = {
    "Zoom-symbolic": "Zoom",
    "bitwarden-symbolic": "bitwarden.svg",
    "com.github.iwalton3.jellyfin-mpv-shim-symbolic": "jellyfin.svg",
    "com.obsproject.Studio-symbolic": "obsstudio.svg",
    "feishin-symbolic": "feishin",
    "obs-tray": "obsstudio.svg",
    "obs-tray-active": "obsstudio-active.svg",
    "obs-tray-paused": "obsstudio-paused.svg",
    "org.coolercontrol.CoolerControl-symbolic": "coolercontrol.svg",
    "signal-desktop-symbolic": "signal.svg",
    "spotify-client-symbolic": "spotify.svg",
    "steam-symbolic": "steam.svg",
    "sunshine-symbolic": "sunshine.svg",
    "t3code-symbolic": "t3code",
    "vesktop-symbolic": "vesktop.svg",
}
TRAY_ALIASES = {
    "Zoom-symbolic": "zoom-symbolic",
    "signal-desktop-symbolic": "signal-symbolic",
    "spotify-client-symbolic": "spotify-symbolic",
}
SYMBOL_SIZE = 14


def svg_element(parent, name, **attributes):
    return SubElement(parent, f"{{{SVG}}}{name}", attributes)


def draw_tile(tint):
    root = Element(f"{{{SVG}}}svg", viewBox="0 0 512 512", width="512", height="512")
    defs = svg_element(root, "defs")
    face = svg_element(defs, "linearGradient", id="tile-face", x2="0", y2="1")
    svg_element(face, "stop", **{"stop-color": "#292a2d"})
    svg_element(face, "stop", offset="1", **{"stop-color": "#121315"})
    glow = svg_element(
        defs, "radialGradient", id="tile-glow", cx=".5", cy=".28", r=".72"
    )
    svg_element(glow, "stop", **{"stop-color": tint, "stop-opacity": ".15"})
    svg_element(glow, "stop", offset="1", **{"stop-color": tint, "stop-opacity": "0"})
    rim = svg_element(defs, "linearGradient", id="tile-rim", x2="0", y2="1")
    svg_element(rim, "stop", **{"stop-color": "#b9bdc5", "stop-opacity": ".52"})
    svg_element(
        rim, "stop", offset=".35", **{"stop-color": "#92959e", "stop-opacity": ".2"}
    )
    svg_element(
        rim, "stop", offset=".73", **{"stop-color": "#000", "stop-opacity": ".32"}
    )
    svg_element(
        rim, "stop", offset="1", **{"stop-color": "#888c95", "stop-opacity": ".36"}
    )
    svg_element(root, "path", d=TILE, fill="url(#tile-face)")
    svg_element(root, "path", d=TILE, fill="url(#tile-glow)")
    svg_element(
        root,
        "path",
        d=TILE,
        fill="none",
        stroke="url(#tile-rim)",
        transform="translate(2.56 2.56) scale(.99)",
        **{"stroke-width": "5"},
    )
    return root


# Rasterize a drawing with the tool on PATH.
def render(svg):
    png = subprocess.run(  # ruff: ignore[subprocess-without-shell-equals-true]
        ["rsvg-convert", "--width", str(MEASURE), "--keep-aspect-ratio"],  # ruff: ignore[start-process-with-partial-path]
        input=svg,
        check=True,
        capture_output=True,
    ).stdout
    with Image.open(BytesIO(png), formats=["PNG"]) as rendered:
        return rendered.convert("RGBA")


# Return the bounds of the solid pixels and the share of them that is inked.
def ink_bounds(artwork):
    solid = artwork.getchannel("A").point(lambda alpha: 255 * (alpha >= SOLID))
    bounds = solid.getbbox()
    if bounds is None:
        raise ValueError("The drawing is transparent")
    left, top, right, bottom = bounds
    return bounds, solid.histogram()[255] / ((right - left) * (bottom - top))


# Tile units per drawing unit for a mark of this size and density.
def optical_scale(width, height, ink):
    wanted = MARK_SIZE * max(ink, THIN) ** -THIN_GROWTH / math.sqrt(width * height)
    return FACE * min(wanted, MARK_LIMIT / max(width, height))


def view_box(source):
    if box := source.get("viewBox"):
        return tuple(map(float, box.replace(",", " ").split()))
    return 0.0, 0.0, float(source.get("width")), float(source.get("height"))


# Return the mark of an icon and the view box of its drawing.
def read_mark(icon):
    source = parse(icon.file).getroot()
    mark = Element(f"{{{SVG}}}g")
    for selector in icon.layers:
        layer = source.find(selector, NAMESPACES)
        if layer is None or len(source.findall(selector, NAMESPACES)) != 1:
            raise ValueError(f"{icon.file}: expected one matching layer for {selector}")
        mark.append(layer)
    if not icon.layers:
        mark.extend(source)
    for selector, attribute, value in icon.recolor:
        layer = mark.find(selector, NAMESPACES)
        if layer is None:
            raise ValueError(f"{icon.file}: missing paint layer {selector}")
        layer.set(attribute, value)
    if icon.ink is not None:
        mark.set("fill", icon.ink)
        for element in mark.iter():
            if element.get("stroke") == "#000":
                element.set("stroke", icon.ink)
    return mark, view_box(source)


# Measure a mark in the units of its own drawing.
def mark_bounds(mark, box):
    drawing = Element(f"{{{SVG}}}svg", viewBox=" ".join(f"{side:g}" for side in box))
    drawing.append(mark)
    artwork = render(tostring(drawing))
    unit = box[2] / artwork.width
    (left, top, right, bottom), ink = ink_bounds(artwork)
    return (
        box[0] + left * unit,
        box[1] + top * unit,
        (right - left) * unit,
        (bottom - top) * unit,
        ink,
    )


def draw_icon(icon):
    mark, box = read_mark(icon)
    x, y, width, height, ink = mark_bounds(mark, box)
    scale = optical_scale(width, height, ink)
    mark.set(
        "transform",
        f"translate(256 256) scale({scale:.6f}) translate({-x - width / 2:.4f} {-y - height / 2:.4f})",
    )
    root = draw_tile(icon.tint)
    root.append(mark)
    return root


# Draw the mark in one colour on the grid of the symbolic icons, for the tray.
def draw_symbol(icon):
    mark, box = read_mark(icon)
    for element in mark.iter():
        if element.get("fill") not in {None, "none"}:
            element.set("fill", "currentColor")
        if element.get("stroke") not in {None, "none"}:
            element.set("stroke", "currentColor")
        element.attrib.pop("style", None)
    mark.set("fill", "currentColor")
    x, y, width, height, _ = mark_bounds(mark, box)
    scale = SYMBOL_SIZE / max(width, height)
    mark.set(
        "transform",
        f"translate(8 8) scale({scale:.6f}) translate({-x - width / 2:.4f} {-y - height / 2:.4f})",
    )
    root = Element(f"{{{SVG}}}svg", viewBox="0 0 16 16", width="16", height="16")
    root.append(mark)
    return root


def read_artwork(path):
    if path.suffix != ".svg":
        with Image.open(path, formats=["PNG"]) as original:
            return original.convert("RGBA")
    return render(path.read_bytes())


# Whether artwork already fills a rounded square of its own.
def is_tile(artwork):
    width, height = artwork.size
    alpha = artwork.getchannel("A")
    opaque = sum(alpha.histogram()[SOLID:]) / (width * height)
    return opaque > TILE_COVERAGE and math.isclose(width, height, rel_tol=0.05)


def draw_native_icon(path):
    # Remove transparent padding while preserving the vendor's pixels and aspect ratio.
    artwork = read_artwork(path)
    drawing = artwork.crop(artwork.getbbox())
    png = BytesIO()
    drawing.save(png, format="PNG")
    root = draw_tile("#a0a0a0")
    image = Element(f"{{{SVG}}}image")
    image.set(
        f"{{{XLINK}}}href",
        "data:image/png;base64," + b64encode(png.getvalue()).decode("ascii"),
    )
    if is_tile(drawing):
        # Its own tile takes the shared silhouette, under the shared rim.
        clip = svg_element(root.find("s:defs", NAMESPACES), "clipPath", id="tile-clip")
        svg_element(clip, "path", d=TILE)
        image.set("clip-path", "url(#tile-clip)")
        frame = {"x": 32, "y": 32, "width": FACE, "height": FACE}
        root.insert(len(root) - 1, image)
    else:
        (left, top, right, bottom), ink = ink_bounds(drawing)
        scale = optical_scale(right - left, bottom - top, ink)
        frame = {
            "x": 256 - (left + right) / 2 * scale,
            "y": 256 - (top + bottom) / 2 * scale,
            "width": drawing.width * scale,
            "height": drawing.height * scale,
        }
        root.append(image)
    for side, value in frame.items():
        image.set(side, f"{value:.2f}")
    return root


def icon_catalog(args):
    colloid = args.colloid
    marks = args.marks
    brands = marks / "brands"
    return (
        Icon(
            "org.gnome.Nautilus",
            colloid / "org.gnome.Nautilus.svg",
            ("s:defs", "s:g[@transform='translate(-.106 -.263)scale(1.0126)']"),
            "#4ba9dc",
        ),
        Icon(
            "com.mitchellh.ghostty",
            colloid / "com.mitchellh.ghostty.svg",
            (
                "s:g/s:path[@fill='#28283f']",
                "s:g/s:path[6][@fill='#dadfff']",
                "s:g/s:path[8][@stroke='#28283f']",
                "s:g/s:path[10][@stroke='#28283f']",
            ),
            "#4979d3",
            (("s:path[@fill='#28283f']", "fill", "#40558b"),),
        ),
        Icon(
            "visual-studio-code",
            colloid / "vscode.svg",
            (
                "s:defs",
                "s:g/s:path[@fill='#1ab3f6']",
                "s:g/s:path[@fill='url(#b)']",
                "s:g/s:path[@fill='url(#d)']",
            ),
            "#267cc4",
        ),
        Icon("t3code", args.t3code, ("s:path[@fill='white']",)),
        Icon(
            "zen-browser",
            colloid / "zen-browser.svg",
            ("s:g[@stroke='#f76f53']",),
            "#a49d84",
            (("s:g", "stroke", "#f0ebdc"),),
        ),
        Icon(
            "signal-desktop",
            colloid / "signal-desktop.svg",
            ("s:path[@fill='#f2f2f2']", "s:path[@fill='#b4dcf3']"),
            "#4f65f6",
            (
                ("s:path[@fill='#f2f2f2']", "fill", "#9bb4ff"),
                ("s:path[@fill='#b4dcf3']", "fill", "#d2ddff"),
            ),
        ),
        Icon(
            "dev.vencord.Vesktop",
            args.vesktop,
            ("s:path[@fill='#eb7396']", "s:g"),
            "#eb7396",
        ),
        Icon(
            "org.gnome.Calendar",
            marks / "calendar.svg",
            (),
            "#b95757",
        ),
        Icon(
            "org.gnome.Papers",
            marks / "papers.svg",
            (),
            "#a84b51",
        ),
        Icon(
            "org.gnome.Calculator",
            marks / "calculator.svg",
            (),
            "#787580",
        ),
        Icon("blueman", marks / "bluetooth.svg", tint="#548de5"),
        Icon(
            "preferences-system",
            colloid / "preferences-system.svg",
            ("s:path[3][@fill='#fff']",),
            recolor=(("s:path", "fill", "#d1d3d9"),),
        ),
        Icon(
            "bitwarden",
            args.papirus / "bitwarden.svg",
            ("s:path[@style='fill:#efefef']",),
            "#4b77c3",
        ),
        Icon(
            "cursor",
            colloid / "cursor.svg",
            (
                "s:defs",
                "s:path[@fill='url(#a)']",
                "s:path[@fill='url(#b)']",
                "s:path[@fill='url(#c)']",
                "s:path[@fill='#e4e4e4']",
                "s:path[7][@fill='#fff']",
            ),
        ),
        Icon(
            "org.gnome.Console",
            colloid / "org.gnome.Console.svg",
            ("s:g[@fill='#fff']",),
        ),
        Icon(
            "org.gnome.Decibels",
            colloid / "org.gnome.Decibels.svg",
            (
                "s:defs",
                "s:path[@fill='#f6f5f4']",
                "s:g[@transform='translate(5.34 6.495)scale(.41662)']",
            ),
            "#9e5297",
        ),
        Icon(
            "feishin",
            args.feishin,
            ("s:g",),
            recolor=(
                ("s:g/s:circle", "style", "fill:#dedfe5"),
                ("s:g/s:path[1]", "style", "fill:#dedfe5"),
                ("s:g/s:path[2]", "style", "fill:#dedfe5"),
            ),
        ),
        Icon(
            "chatgpt",
            args.chatgpt,
            ("s:path[@id='path1579']",),
        ),
        Icon("com.obsproject.Studio", brands / "obsstudio.svg", ink="#e9ebef"),
        Icon("handy", brands / "handy.svg", tint="#faa2ca", ink="#faa2ca"),
        Icon(
            "org.coolercontrol.CoolerControl",
            brands / "coolercontrol.svg",
            tint="#9a5cff",
        ),
        Icon("satty", brands / "satty.svg", tint="#15b788"),
        Icon("spotify-client", brands / "spotify.svg", tint="#1ed760", ink="#1ed760"),
        Icon(
            "chromium",
            colloid / "chromium.svg",
            ("s:g", "s:circle[@r='9.224']", "s:circle[@r='7.308']"),
            "#5d96f5",
        ),
        Icon(
            "steam",
            args.papirus / "steam.svg",
            (
                "s:path[@style='fill:#1955aa']",
                "s:path[3][@style='fill:#ffffff']",
                "s:path[4][@style='fill:#ffffff']",
                "s:path[5][@style='fill:#ffffff']",
                "s:circle[@style='fill:#ffffff']",
                "s:path[6][@style='fill:#ffffff']",
            ),
            "#1955aa",
        ),
        Icon(
            "helium",
            args.papirus / "helium.svg",
            ("s:path[@style='fill:#ffffff']",),
            "#6b7fc8",
        ),
        Icon(
            "org.gnome.Contacts",
            colloid / "org.gnome.Contacts.svg",
            ("s:path[3][@fill='#fff']", "s:path[@opacity='.2']"),
            "#5e9cf3",
            (("s:path[@fill='#fff']", "fill", "#c6d8f1"),),
        ),
        Icon(
            "org.gnome.baobab",
            args.papirus / "org.gnome.baobab.svg",
            (),
            "#4a99be",
        ),
        Icon(
            "mpv",
            colloid / "mpv.svg",
            ("s:path[3][@fill='#fff']",),
            "#1eadf4",
            (("s:path", "fill", "#67c9ff"), ("s:path", "opacity", "1")),
        ),
        Icon(
            "nix-snowflake",
            colloid / "nix-snowflake.svg",
            ("s:path[@fill='#7ebae4']", "s:path[@fill='#5277c3']"),
            "#5277c3",
        ),
        Icon(
            "nvim",
            colloid / "nvim.svg",
            ("s:defs", "s:g"),
            "#5db54e",
        ),
        Icon(
            "org.gnome.Weather",
            colloid / "org.gnome.Weather.svg",
            ("s:circle[@fill='#ffba26']", "s:path[@opacity='.85']"),
            "#33c4fe",
            (("s:path", "opacity", "1"),),
        ),
        Icon(
            "org.prismlauncher.PrismLauncher",
            colloid / "org.prismlauncher.PrismLauncher.svg",
            ("s:g", "s:path[3]", "s:path[4]", "s:path[5]"),
            "#7ab392",
        ),
        Icon(
            "com.github.iwalton3.jellyfin-mpv-shim",
            colloid / "com.github.iwalton3.jellyfin-mpv-shim.svg",
            ("s:defs", "s:g"),
            "#7b6fd6",
        ),
        Icon(
            "google-drive",
            colloid / "google-drive.svg",
            ("s:defs", "s:path[3]", "s:path[4]", "s:path[5]"),
            "#2b88fa",
        ),
        Icon(
            "wootility",
            colloid / "wootility.svg",
            ("s:path[3]", "s:rect[3]", "s:path[4]"),
            recolor=(
                ("s:path[1]", "style", "fill:#eceef2"),
                ("s:rect", "style", "fill:#1c1d20"),
                ("s:path[2]", "style", "fill:#eceef2"),
            ),
        ),
        Icon(
            "Zoom",
            colloid / "Zoom.svg",
            ("s:path[@fill='#fff']",),
            "#4f7cff",
            (("s:path", "fill", "#7ea2ff"),),
        ),
        *(
            Icon(
                name,
                marks / "phosphor" / f"{symbol}.svg",
                (),
                tint=ink,
                ink=ink,
            )
            for name, (symbol, ink) in SYMBOL_ICONS.items()
        ),
    )


def main():
    parser = ArgumentParser(description=__doc__)
    for name in (
        "destination",
        "tray",
        "colloid",
        "papirus",
        "chatgpt",
        "t3code",
        "vesktop",
        "feishin",
        "marks",
        "native_artwork",
    ):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()

    register_namespace("", SVG)
    register_namespace("xlink", XLINK)
    catalog = {icon.name: icon for icon in icon_catalog(args)}
    for icon in catalog.values():
        ElementTree(draw_icon(icon)).write(
            args.destination / f"{icon.name}.svg",
            encoding="utf-8",
        )
    for name, source in TRAY_SYMBOLS.items():
        mark = catalog.get(source) or Icon(name, args.marks / "brands" / source)
        ElementTree(draw_symbol(mark)).write(
            args.tray / f"{name}.svg",
            encoding="utf-8",
        )
    for name, alias in TRAY_ALIASES.items():
        (args.tray / f"{alias}.svg").symlink_to(f"{name}.svg")
    native_marks = json.loads(args.native_artwork.read_text(encoding="utf-8"))
    for name, file_name in native_marks.items():
        if not re.fullmatch(r"[a-zA-Z0-9_.-]+", name):
            raise ValueError(f"Invalid native icon name: {name}")
        ElementTree(draw_native_icon(Path(file_name))).write(
            args.destination / f"{name}.svg",
            encoding="utf-8",
        )
    for icon, aliases in APP_ALIASES.items():
        target = args.destination / f"{icon}.svg"
        if not target.is_file():
            raise ValueError(f"Missing application artwork for aliases: {icon}")
        for alias in aliases:
            (args.destination / f"{alias}.svg").symlink_to(target.name)


if __name__ == "__main__":
    main()
