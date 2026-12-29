"""Draw the symbols Phosphor lacks.

These are the status indicators whose levels must line up, and series whose members
must be told apart: speaker positions, aspect ratios, pen widths, playback speeds and
turns.
"""

import math

from geometry import (
    BOX,
    GAP,
    HEAVY,
    STROKE,
    arc_line,
    circle,
    cut,
    from_data,
    grown,
    line,
    mirrored,
    outlined,
    place,
    polygon,
    polyline,
    rounded_polygon,
    rounded_rect,
    slashed,
    stroked,
    turned,
    union,
    without_specks,
)

MIDDLE = BOX / 2


# Two switches, one on and one off: the quick controls.
def switches(filled):
    def switch(y, on):
        body = rounded_rect(30, y, 196, 84, 42)
        knob = circle(184 if on else 72, y + 42, 21)
        if filled:
            return cut(body, knob)
        return union(outlined(rounded_rect(36, y + 6, 184, 72, 36), STROKE * 0.9), knob)

    return union(switch(36, True), switch(136, False))


# Wi-Fi. Every level has the same foot and radii, so the fan never shifts.
WIFI_FOOT = (MIDDLE, 196)
WIFI_RADII = (50, 98, 146)


def wifi(level):
    x, y = WIFI_FOOT
    arcs = [arc_line(x, y, r, 225, 315, HEAVY) for r in WIFI_RADII[:level]]
    return union(circle(x, y - 2, 17), *arcs)


def wifi_alert():
    x, y = WIFI_FOOT
    mark = union(line(x, 112, x, 158, HEAVY), circle(x, y - 2, 15))
    fan = cut(
        union(*[arc_line(x, y, r, 225, 315, HEAVY) for r in WIFI_RADII[1:]]),
        grown(mark, GAP),
    )
    return union(fan, mark)


# Wired network: three dots between angle brackets.
def ethernet():
    y = MIDDLE
    dots = [circle(x, y, 13) for x in (MIDDLE - 38, MIDDLE, MIDDLE + 38)]
    left = polyline([(74, y - 52), (24, y), (74, y + 52)])
    right = polyline([(182, y - 52), (232, y), (182, y + 52)])
    return union(left, right, *dots)


# Battery: the charge fills the case by its share.
BATTERY = (16, 72, 206, 112, 34)


def battery(level):
    x, y, w, h, r = BATTERY
    wall, inset = STROKE * 0.8, STROKE * 0.8 + 11
    case = outlined(
        rounded_rect(x + wall / 2, y + wall / 2, w - wall, h - wall, r - wall / 2), wall
    )
    cap = cut(
        circle(228, y + h / 2, 17), polygon([(0, 0), (231, 0), (231, BOX), (0, BOX)])
    )
    parts = [case, cap]
    if level > 0:
        inner = w - inset * 2
        charge = max(inner * level, 22)
        parts.append(
            rounded_rect(x + inset, y + inset, charge, h - inset * 2, r - inset + 3)
        )
    return union(*parts)


def bolt(scale=1.0):
    points = [(12, -82), (-52, 14), (-8, 14), (-14, 82), (52, -16), (8, -16)]
    x, y, w, h, _ = BATTERY
    cx, cy = x + w / 2, y + h / 2
    return rounded_polygon([(cx + px * scale, cy + py * scale) for px, py in points], 5)


def plug_mark():
    x, y, w, h, _ = BATTERY
    cx, cy = x + w / 2, y + h / 2
    head = union(
        rounded_rect(cx - 34, cy - 34, 68, 30, 8),
        circle(cx, cy - 4, 34),
        rounded_rect(cx - 8, cy, 16, 72, 8),
    )
    head = cut(head, polygon([(0, 0), (BOX, 0), (BOX, cy - 34), (0, cy - 34)]))
    prongs = [rounded_rect(px - 7, cy - 70, 14, 48, 7) for px in (cx - 17, cx + 17)]
    return union(head, *prongs)


def battery_with(mark, level=1.0):
    return union(cut(battery(level), grown(mark, GAP * 0.9)), mark)


def battery_alert():
    x, y, w, h, _ = BATTERY
    cx, cy = x + w / 2, y + h / 2
    return union(
        battery(0), line(cx, cy - 26, cx, cy + 4, STROKE), circle(cx, cy + 27, 11.5)
    )


def earbuds():
    def bud(side):
        head = circle(MIDDLE + side * 50, 82, 36)
        left = MIDDLE + side * 73 - 13
        stem = rounded_rect(left, 82, 26, 134, 13)
        neck = polygon([(left, 82), (left + 26, 82), (left + 26, 110), (left, 110)])
        return union(head, neck, stem)

    return union(bud(-1), bud(1))


# Four corners around a dot: taking a picture of the screen.
def _corners():
    near, reach, r = 44, 44, 22
    corners = []
    for turn in range(4):
        points = [(near, near + reach), (near, near + r)]
        corner = union(
            line(*points[0], *points[1]),
            arc_line(near + r, near + r, r, 180, 270),
            line(near + r, near, near + reach, near),
        )
        angle = math.radians(90 * turn)
        c, s = round(math.cos(angle)), round(math.sin(angle))
        corners.append(
            corner.transform(
                c,
                s,
                -s,
                c,
                MIDDLE - c * MIDDLE + s * MIDDLE,
                MIDDLE - s * MIDDLE - c * MIDDLE,
            )
        )
    return corners


def viewfinder_symbol(filled):
    lens = circle(MIDDLE, MIDDLE, 34)
    return union(*_corners(), lens if filled else outlined(circle(MIDDLE, MIDDLE, 30)))


# The snowflake of NixOS, for the system menu: six lambdas, drawn narrower than in
# the logo so the gaps between them survive at menu bar size.
# Geometry: https://github.com/NixOS/nixos-artwork, CC BY 4.0, Tim Cuthbertson.
LAMBDA = (
    (309.549, -710.388),
    (431.746, -498.713),
    (375.589, -498.186),
    (342.965, -555.056),
    (310.109, -498.490),
    (282.206, -498.501),
    (267.915, -523.191),
    (314.726, -603.681),
    (281.497, -661.507),
)
LAMBDA_CENTRE = (407.22, -715.53)


def snowflake():
    scale = 236 / 500
    # Widens the gaps between the arms, and takes the edge off their corners.
    inset, corner = 1.2, 1.6
    arms = []
    for index in range(6):
        angle = math.radians(60 * index)
        c, s = math.cos(angle), math.sin(angle)
        points = []
        for px, py in LAMBDA:
            dx, dy = (px - LAMBDA_CENTRE[0]) * scale, (py - LAMBDA_CENTRE[1]) * scale
            points.append((MIDDLE + dx * c - dy * s, MIDDLE + dx * s + dy * c))
        shape = polygon(points)
        core = cut(shape, stroked(shape, (inset + corner) * 2))
        arms.append(grown(core, corner))
    return union(*arms)


# Speaker, sun and microphone, in points with the vertical middle at zero.
def speaker(waves, width):
    r = 1.2
    body = rounded_polygon(
        [
            (r, 5.4 - r),
            (5.6, 5.4 - r),
            (14.5 - r, 11 - r),
            (14.5 - r, -11 + r),
            (5.6, -5.4 + r),
            (r, -5.4 + r),
        ],
        r,
    )
    radii = (6.3, 11.9, 17.3)
    return union(
        body, *[arc_line(14, 0, radius, -39, 39, width) for radius in radii[:waves]]
    )


# A slash would leave too little of the solid body at 16 px.
def speaker_mute(width):
    cross = [line(18, y, 25.4, -y, width) for y in (-3.7, 3.7)]
    return union(speaker(0, width), *cross)


def sun_rays(width):
    rays = []
    for index in range(8):
        angle = math.tau * index / 8
        dx, dy = math.cos(angle), math.sin(angle)
        rays.append(line(9.7 * dx, 9.7 * dy, 12.5 * dx, 12.5 * dy, width))
    return union(circle(0, 0, 6.3), *rays)


def sun_dots(radius=1.35):
    turn = math.tau / 8
    dots = [
        circle(10 * math.cos(turn * i), 10 * math.sin(turn * i), radius)
        for i in range(8)
    ]
    return union(circle(0, 0, 6.3), *dots)


def microphone(width):
    capsule = rounded_rect(-4.6, -11.9, 9.2, 14.9, 4.6)
    cradle = arc_line(0, -1.8, 8.1, 0, 180, width)
    arms = [line(x, -1.8, x, -3.6, width) for x in (-8.1, 8.1)]
    foot = [line(0, 6.3, 0, 10.9, width), line(-4.6, 10.9, 4.6, 10.9, width)]
    return union(capsule, cradle, *arms, *foot)


def point_slashed(shape, start, end, width):
    clear = line(*start, *end, width + 3.2)
    return union(cut(shape, clear), line(*start, *end, width))


# A symbol cut out of a plate at `scale`, for marks that lie on top of a picture.
def knocked_out(plate, inner, scale):
    return cut(plate, place(inner, scale, *(MIDDLE * (1 - scale),) * 2))


# A second symbol in the lower right corner, at half size and full weight.
def badged(shape, badge, outline):
    x = y = 184
    if badge == "alert":
        mark = union(line(x, y - 40, x, y + 6, HEAVY), circle(x, y + 36, HEAVY * 0.6))
    else:
        mark = place(outline(badge, HEAVY / 0.5), 0.5, x - MIDDLE / 2, y - MIDDLE / 2)
    rest = without_specks(cut(shape, circle(x, y, 44 + GAP * 1.8)), STROKE**2)
    return union(rest, mark)


# Move a shape's ink to the middle of the box.
def centred_ink(shape):
    x0, y0, x1, y1 = shape.bounds
    return place(shape, 1, MIDDLE - (x0 + x1) / 2, MIDDLE - (y0 + y1) / 2)


# The right or left half of a symbol's area filled in.
def half_filled(shape, side):
    solid = max(shape.contours, key=lambda contour: abs(contour.area))
    area = union(solid)
    x = MIDDLE if side == "left" else 0
    half = cut(area, polygon([(x, 0), (x + MIDDLE, 0), (x + MIDDLE, BOX), (x, BOX)]))
    return union(shape, half)


# Phosphor's keyboard and touchpad are hatched with lines that run together at 16 px.
def keyboard(filled):
    keys = [circle(x, 108, 13) for x in (76, 128, 180)]
    keys.append(line(100, 152, 156, 152))
    if filled:
        return cut(rounded_rect(16, 48, 224, 160, 24), *keys)
    return union(outlined(rounded_rect(24, 56, 208, 144, 16)), *keys)


def touchpad(filled):
    buttons = [line(40, 160, 216, 160), line(MIDDLE, 160, MIDDLE, 208)]
    if filled:
        return cut(rounded_rect(32, 40, 192, 176, 24), *buttons)
    return union(outlined(rounded_rect(40, 48, 176, 160, 16)), *buttons)


def record_dot():
    return union(outlined(circle(MIDDLE, MIDDLE, 96)), circle(MIDDLE, MIDDLE, 60))


# The sun on the horizon with the way it moves.
def sun_moves(up):
    x, y = MIDDLE, 196
    rays = []
    for angle in (205, 335):
        c, s = math.cos(math.radians(angle)), math.sin(math.radians(angle))
        rays.append(line(x + 84 * c, y + 84 * s, x + 102 * c, y + 102 * s))
    start, tip = (102, 36) if up else (36, 102)
    arrow = union(
        line(x, start, x, tip), arrow_head(x, tip, math.radians(-90 if up else 90), 50)
    )
    sun = arc_line(x, y, 48, 180, 360)
    return centred_ink(union(sun, line(20, y, 236, y), *rays, arrow))


# Where a loudspeaker stands: it faces the listener in the middle of the room.
SPEAKER_POSITIONS = {
    "center": 90,
    "front-left-of-center": 67.5,
    "front-right-of-center": 112.5,
    "left": 45,
    "right": 135,
    "left-side": 0,
    "right-side": 180,
    "left-back": -45,
    "right-back": 225,
    "center-back": 270,
}


# Frames of each picture format, wide enough apart to differ at 16 px.
ASPECT_RATIOS = {
    "16to9": (216, 110),
    "3to2": (212, 132),
    "4to3": (204, 150),
    "5to4": (192, 166),
    "square": (176, 176),
    "portrait": (136, 208),
}


def frame(width, height):
    return outlined(
        rounded_rect(
            MIDDLE - width / 2, MIDDLE - height / 2, width, height, STROKE * 0.75
        )
    )


# A pen stroke in four widths, the first for "as thin as possible".
PEN_WIDTHS = (9, 18, 32, 48)
SQUIGGLE = "M52 172C60 92 100 60 116 96S108 192 140 176S176 88 204 84"


def pen_stroke(width):
    return stroked(from_data(SQUIGGLE), width)


# Ten seconds back or forward.
def skip_ten(forward):
    x, y, r = MIDDLE, 132, 96
    turn = union(
        arc_line(x, y, r, 180, 360),
        polyline([(x - r - 28, y - 32), (x - r, y), (x - r + 32, y - 28)]),
    )
    one = polyline([(88, 142), (106, 128), (106, 212)])
    zero = outlined(rounded_rect(140, 128, 44, 84, 22))
    return union(mirrored(turn) if forward else turn, one, zero)


# A dial whose needle leans by `lean` degrees.
def dial(lean):
    x, y, r = MIDDLE, 148, 98
    angle = math.radians(lean - 90)
    tip = (x + 62 * math.cos(angle), y + 62 * math.sin(angle))
    return union(arc_line(x, y, r, 155, 385), line(x, y, *tip), circle(x, y, 19))


def arrow_head(x, y, angle, size):
    points = []
    for side in (-0.75 * math.pi, 0, 0.75 * math.pi):
        reach = size if side else 0
        points.append((
            x + reach * math.cos(angle + side),
            y + reach * math.sin(angle + side),
        ))
    return polyline(points)


# A road that turns by `turn` degrees, seen from below.
def road(turn):
    angle = math.radians(turn - 90)
    tip = (124 * math.cos(angle), 124 * math.sin(angle))
    # A road that comes back runs beside its own start.
    path = polyline([(0, 124 if turn <= 90 else 190), (0, 0), tip])
    return centred_ink(union(path, arrow_head(*tip, angle, 62)))


# Stay on this side of a fork.
def road_keep():
    path = polyline([(88, 224), (88, 184), (160, 112), (160, 32)])
    return centred_ink(union(path, arrow_head(160, 32, -math.pi / 2, 62)))


def roundabout():
    x, y, r = MIDDLE, 144, 50
    ring = outlined(circle(x, y, r))
    ways = [line(x, y + r, x, 232), line(x, y - r, x, 26)]
    return union(ring, *ways, arrow_head(x, 26, -math.pi / 2, 62))


# Someone in front of a screen: the screen is shared. The picture on the screen is a
# symbol of its own, shown dimmed behind this one.
SCREEN = (14, 50, 194, 156, 26)
VIEWER = 190


def viewer():
    foot = SCREEN[1] + SCREEN[3]
    chest = cut(
        circle(VIEWER, foot, 52),
        polygon([(0, foot), (BOX, foot), (BOX, BOX * 2), (0, BOX * 2)]),
    )
    return union(circle(VIEWER, 114, 26), chest)


def shared_screen():
    x, y, w, h, r = SCREEN
    half = STROKE / 2
    wall = outlined(rounded_rect(x + half, y + half, w - STROKE, h - STROKE, r - half))
    rest = without_specks(cut(wall, grown(viewer(), GAP)), STROKE**2 / 2)
    return union(rest, viewer())


def shared_screen_picture():
    x, y, w, h, _ = SCREEN
    inset = STROKE + GAP * 0.6
    picture = rounded_rect(x + inset, y + inset, w - inset * 2, h - inset * 2, 5)
    return without_specks(cut(picture, grown(viewer(), GAP)), STROKE**2)


# The letter of the underline symbol over a wavy line.
def squiggly_underline():
    letter = from_data("M184 40V112A56 56 0 0 1 72 112V40")
    wave = from_data("M48 224Q68 192 88 212T128 212T168 212T208 208")
    return union(stroked(letter), stroked(wave, STROKE * 0.9))


# A broad pen with a slanted tip over the line it marks. Phosphor's has more strokes
# than fit in 16 pixels.
def highlighter(filled):
    body = polygon([(86, 0), (170, 0), (170, 112), (148, 148), (108, 148), (86, 112)])
    tip = rounded_polygon([(112, 158), (144, 158), (144, 186), (112, 214)], 6)
    pen = union(outlined(body), tip)
    if filled:
        pen = union(pen, body)
    return union(turned(pen, 45), line(132, 220, 222, 220))


# A calendar with one row marked.
def calendar_week(outline):
    return union(outline("calendar-blank"), rounded_rect(72, 128, 112, 44, 14))


# The number of tabs is unknown or too high to write in the square.
def square_infinity(outline):
    mark = place(outline("infinity", STROKE / 0.55), 0.55, *(MIDDLE * 0.45,) * 2)
    return union(outline("square"), mark)


# name -> (outline, filled) in the common box. A name that Phosphor also has replaces
# its drawing.
def boxed_symbols(phosphor):
    outline = phosphor.outline
    unit = 6.9
    weight = STROKE / unit

    def same(shape):
        return shape, shape

    # The speaker body keeps its place at every volume.
    def audio(shape):
        return same(place(shape, unit, 20, MIDDLE))

    def centred(shape, scale=unit):
        return same(place(shape, scale, MIDDLE, MIDDLE))

    return {
        "switches": (switches(False), switches(True)),
        **{f"wifi-{level}": same(wifi(level)) for level in range(4)},
        "wifi-alert": same(wifi_alert()),
        "wifi-off": same(slashed(wifi(3))),
        "ethernet": same(ethernet()),
        "ethernet-off": same(slashed(ethernet())),
        "battery-0": same(battery(0)),
        "battery-1": same(battery(0.2)),
        "battery-2": same(battery(0.45)),
        "battery-3": same(battery(0.7)),
        "battery-4": same(battery(1)),
        "battery-charging": same(battery_with(bolt())),
        "battery-plugged": same(battery_with(plug_mark())),
        "battery-alert": same(battery_alert()),
        "earbuds": same(earbuds()),
        "viewfinder": (viewfinder_symbol(False), viewfinder_symbol(True)),
        "nixos": same(snowflake()),
        "speaker-0": audio(speaker(0, weight)),
        "speaker-1": audio(speaker(1, weight)),
        "speaker-2": audio(speaker(2, weight)),
        "speaker-3": audio(speaker(3, weight)),
        "speaker-mute": audio(speaker_mute(weight)),
        "sun-min": centred(sun_dots(1.6), 7.6),
        "sun-max": centred(sun_rays(STROKE / 7.6), 7.6),
        "mic": centred(microphone(STROKE / 8), 8),
        "mic-off": centred(
            point_slashed(
                microphone(STROKE / 8), (-8.8, -11.2), (8.8, 11.2), STROKE / 8
            ),
            8,
        ),
        **{
            f"speaker-at-{name}": same(
                turned(place(speaker(1, STROKE / 7.8), 7.8, 50, MIDDLE), angle)
            )
            for name, angle in SPEAKER_POSITIONS.items()
        },
        **{f"frame-{name}": same(frame(*s)) for name, s in ASPECT_RATIOS.items()},
        **{f"pen-{i}": same(pen_stroke(width)) for i, width in enumerate(PEN_WIDTHS)},
        "highlighter": (highlighter(False), highlighter(True)),
        "skip-back-ten": same(skip_ten(False)),
        "skip-forward-ten": same(skip_ten(True)),
        "dial-low": same(dial(-52)),
        "dial-middle": same(dial(0)),
        "dial-high": same(dial(52)),
        "road-slight-right": same(road(45)),
        "road-right": same(road(90)),
        "road-sharp-right": same(road(140)),
        "road-keep-right": same(road_keep()),
        "roundabout": same(roundabout()),
        "north": same(centred_ink(turned(outline("navigation-arrow"), 45))),
        "bullet": same(circle(MIDDLE, MIDDLE, 44)),
        "text-squiggly": same(squiggly_underline()),
        "circle-half": same(half_filled(outline("circle"), "right")),
        "drop-half": same(half_filled(outline("drop-simple"), "right")),
        # As long as the straight arrows.
        "arrow-up-right": same(
            union(line(60, 196, 192, 64), arrow_head(192, 64, -math.pi / 4, 124))
        ),
        "arrow-up-left": same(
            union(line(196, 196, 64, 64), arrow_head(64, 64, -math.pi * 0.75, 124))
        ),
        "square-half-bottom": same(
            union(outline("square"), rounded_rect(40, 128, 176, 88, 8))
        ),
        "star-half": same(half_filled(outline("star"), "left")),
        "record": same(record_dot()),
        "keyboard": (keyboard(False), keyboard(True)),
        "touchpad": (touchpad(False), touchpad(True)),
        "sunrise": same(sun_moves(True)),
        "sunset": same(sun_moves(False)),
        # The bar of the solid ones is thinner than a stroke.
        **{
            name: (outline(name), union(outline(name), phosphor.filled(name)))
            for name in ("skip-back", "skip-forward")
        },
        "calendar-week": same(calendar_week(outline)),
        "shared-screen": same(shared_screen()),
        "shared-screen-picture": same(shared_screen_picture()),
        "square-infinity": same(square_infinity(outline)),
    }
