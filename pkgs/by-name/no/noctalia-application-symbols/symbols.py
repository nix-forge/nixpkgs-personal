"""The desktop's symbols, and the few more that applications need.

build_symbols.py, geometry.py and drawn.py come from the desktop's own set
(noctalia-compact-controls/symbols) through PYTHONPATH, so the weight is the same.
"""

from itertools import starmap

from build_symbols import Library, Phosphor
from geometry import (
    BOX,
    GAP,
    STROKE,
    circle,
    cut,
    grown,
    line,
    outlined,
    place,
    polyline,
    rounded_rect,
    union,
)

MIDDLE = BOX / 2
# The window of Phosphor's sidebar-simple.
WINDOW = (32, 48, 192, 160)
WINDOW_RADIUS = 10


# A window with bars across it at the given lines, and one region filled.
def window(*lines, region=None):
    parts = [outlined(rounded_rect(*WINDOW, WINDOW_RADIUS))]
    parts += list(starmap(line, lines))
    if region:
        x, y, w, h = region
        parts.append(rounded_rect(x, y, w, h, WINDOW_RADIUS))
    return union(*parts)


# Panes of the editor's layout controls: outlined when hidden, filled when shown.
def panes():
    left, top, width, height = WINDOW
    right, bottom = left + width, top + height
    side, floor, rail = 64, 56, 34

    def column(x):
        return (x, top, x, bottom)

    def row(y, start=left, end=right):
        return (start, y, end, y)

    base = bottom - floor
    return {
        "pane-left": window(column(left + side)),
        "pane-left-on": window(region=(left, top, side, height)),
        "pane-right": window(column(right - side)),
        "pane-right-on": window(region=(right - side, top, side, height)),
        "pane-bottom": window(row(base)),
        "pane-bottom-on": window(region=(left, base, width, floor)),
        "pane-bottom-left": window(
            column(right - side), region=(left, base, width - side, floor)
        ),
        "pane-bottom-right": window(
            column(left + side), region=(left + side, base, width - side, floor)
        ),
        "pane-bottom-center": window(
            column(left + side - 8),
            column(right - side + 8),
            region=(left + side - 8, base, width - side * 2 + 16, floor),
        ),
        "pane-rail-left": window(region=(left, top, rail, height)),
        "pane-rail-right": window(region=(right - rail, top, rail, height)),
        "pane-rail-top": window(region=(left, top, width, rail)),
        "pane-rail-bottom": window(region=(left, bottom - rail, width, rail)),
        "pane-center": window(region=(left + 60, top, width - 120, height)),
    }


# Debugger steps: an arrow and the statement it moves around.
def steps(phosphor):
    dot = circle(MIDDLE, 212, 20)

    def arrow(name):
        return union(place(phosphor.outline(name, STROKE / 0.8), 0.8, 25.6, 2), dot)

    over = union(place(phosphor.outline("arrow-arc-right"), 1, 0, -8), dot)
    play = place(phosphor.outline("play"), 0.86, 40, 18)
    resume = union(line(44, 44, 44, 212), play)
    return {
        "step-over": over,
        "step-back": mirrored(over),
        "step-into": arrow("arrow-down"),
        "step-out": arrow("arrow-up"),
        "resume": resume,
        "resume-back": mirrored(resume),
    }


def mirrored(shape):
    return shape.transform(-1, 0, 0, 1, BOX, 0)


# A mark in a corner, clear of the symbol under it.
def badged(shape, mark):
    return union(cut(shape, grown(mark, GAP)), mark)


def drawn(phosphor):
    square = phosphor.outline("square")
    small_x = union(line(106, 106, 150, 150), line(150, 106, 106, 150))
    bug = place(phosphor.outline("bug-beetle", STROKE / 0.6), 0.6, -6, 98)
    shield = place(phosphor.outline("shield", STROKE / 0.55), 0.55, 112, 112)
    front = rounded_rect(40, 88, 128, 128, WINDOW_RADIUS)
    back = polyline([(88, 48), (208, 48), (208, 168)])
    return {
        **panes(),
        **steps(phosphor),
        "sidebar-right": mirrored(phosphor.outline("sidebar-simple")),
        "restore": union(outlined(front), back),
        "remote": union(
            polyline([(40, 64), (104, 120), (40, 176)]),
            polyline([(216, 80), (152, 136), (216, 192)]),
        ),
        "variable": union(phosphor.outline("brackets-square"), small_x),
        "dot-square": union(square, circle(MIDDLE, MIDDLE, 28)),
        "bug-play": badged(place(phosphor.outline("play"), 0.94, 22, -6), bug),
        "play-shield": badged(place(phosphor.outline("play"), 0.94, -8, -6), shield),
        # The letter between two word boundaries.
        "whole-word": union(
            line(36, 56, 36, 200),
            line(220, 56, 220, 200),
            outlined(circle(122, 136, 38)),
            line(160, 98, 160, 174),
        ),
        "regex": union(
            place(phosphor.outline("asterisk", STROKE / 0.8), 0.8, 58, -6),
            circle(52, 200, 20),
        ),
        "replace-all": phosphor.outline("arrow-bend-double-up-right").transform(
            1, 0, 0, -1, 0, BOX
        ),
    }


class Symbols(Library):
    def __init__(self, source):
        super().__init__(Phosphor(source))
        filled = self.phosphor.filled
        self.drawn |= {
            name: (shape, shape) for name, shape in drawn(self.phosphor).items()
        }
        # Corner marks, written after a symbol's name.
        self.marks = {
            "dot": circle(200, 56, 32),
            "sparkle": place(filled("sparkle"), 0.5, 122, -2),
            "changed": circle(188, 188, 32),
            "plus": place(filled("plus-circle"), 0.56, 116, 116),
            "alert": place(filled("warning-circle"), 0.56, 116, 116),
        }

    def __call__(self, symbol):
        name, _, modifier = symbol.partition(".")
        if modifier not in self.marks:
            return super().__call__(symbol)
        return tuple(badged(shape, self.marks[modifier]) for shape in self(name))
