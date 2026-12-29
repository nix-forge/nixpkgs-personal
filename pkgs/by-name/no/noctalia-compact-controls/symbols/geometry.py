"""Shape helpers for symbols: skia paths in a y-down box of BOX units."""

import copy
import math
import re

import pathops
from fontTools.misc.transform import Transform
from fontTools.pens.basePen import BasePen
from fontTools.svgLib.path import parse_path
from fontTools.svgLib.path.shapes import PathBuilder

BOX = 256
# One weight for the whole set: 2 units of a 24-unit grid, the weight of the
# icons in the shell's font that have no counterpart here.
STROKE = BOX / 12
HEAVY = STROKE * 1.2
# Clear space between a slash or badge and the shape it crosses.
GAP = STROKE * 0.75
# Skia's path operations use absolute tolerances, so they run on enlarged shapes.
PRECISION = 64


class _SkiaPen(BasePen):
    """Collect SVG path commands, closing only the contours the source closes."""

    def __init__(self, path):
        super().__init__(None)
        self.path = path

    def _moveTo(self, pt):
        self.path.moveTo(*pt)

    def _lineTo(self, pt):
        self.path.lineTo(*pt)

    def _curveToOne(self, pt1, pt2, pt3):
        self.path.cubicTo(*pt1, *pt2, *pt3)

    def _closePath(self):
        self.path.close()

    def _endPath(self):
        pass


def from_data(data):
    path = pathops.Path()
    parse_path(data, _SkiaPen(path))
    return path


# The affine matrix of an SVG transform list.
def _matrix(transform):
    matrix = Transform()
    for kind, values in re.findall(r"(\w+)\(([^)]*)\)", transform):
        numbers = [float(v) for v in re.split(r"[\s,]+", values.strip())]
        if kind == "translate":
            matrix = matrix.translate(*numbers)
        elif kind == "rotate":
            angle, cx, cy = (*numbers, 0, 0)[:3]
            matrix = (
                matrix.translate(cx, cy).rotate(math.radians(angle)).translate(-cx, -cy)
            )
        elif kind == "matrix":
            matrix = matrix.transform(numbers)
        else:
            raise ValueError(f"unsupported SVG transform: {kind}")
    return matrix


# The geometry of one basic SVG shape element.
def from_element(element):
    element = copy.copy(element)
    transform = element.attrib.pop("transform", None)
    builder = PathBuilder()
    builder.add_path_from_element(element)
    path = pathops.Path()
    for data in builder.paths:
        path.addPath(from_data(data))
    return path.transform(*_matrix(transform)) if transform else path


def place(path, scale, dx, dy):
    return path.transform(scale, 0, 0, scale, dx, dy)


def mirrored(path):
    return path.transform(-1, 0, 0, 1, BOX, 0)


# Turn a shape clockwise about the middle of the box.
def turned(path, degrees):
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    middle = BOX / 2
    return path.transform(c, s, -s, c, middle * (1 - c + s), middle * (1 - s - c))


def _scaled(path, factor):
    return path.transform(factor, 0, 0, factor, 0, 0)


def stroked(path, width=STROKE):
    enlarged = _scaled(path, PRECISION)
    enlarged.stroke(
        width * PRECISION, pathops.LineCap.ROUND_CAP, pathops.LineJoin.ROUND_JOIN, 4
    )
    enlarged.convertConicsToQuads(0.25)
    return _scaled(pathops.simplify(enlarged, fix_winding=True), 1 / PRECISION)


def _combine(first, second, operation):
    result = pathops.op(
        _scaled(first, PRECISION), _scaled(second, PRECISION), operation
    )
    return _scaled(result, 1 / PRECISION)


# Overlay shapes that all wind the same way, for non-zero filling.
#
# Consumers fill with the non-zero rule, so overlaps need no merging. Merging
# them with skia drops contours that only touch.
def union(*shapes):
    result = pathops.Path()
    for shape in shapes:
        result.addPath(shape)
    return result


def cut(shape, *holes):
    for hole in holes:
        shape = _combine(shape, hole, pathops.PathOp.DIFFERENCE)
    return shape


def grown(shape, distance):
    return union(shape, stroked(shape, distance * 2))


def polygon(points):
    # Wind like the curved shapes and strokes, whichever way the points run.
    turn = sum(
        a[0] * b[1] - b[0] * a[1]
        for a, b in zip(points, [*points[1:], points[0]], strict=True)
    )
    if turn < 0:
        points = points[::-1]
    path = pathops.Path()
    path.moveTo(*points[0])
    for point in points[1:]:
        path.lineTo(*point)
    path.close()
    return path


# Round the corners of a polygon whose vertices are already inset by radius.
def rounded_polygon(points, radius):
    return union(polygon(points), stroked(polygon(points), radius * 2))


def polyline(points, width=STROKE):
    path = pathops.Path()
    path.moveTo(*points[0])
    for point in points[1:]:
        path.lineTo(*point)
    return stroked(path, width)


def line(x0, y0, x1, y1, width=STROKE):
    return polyline([(x0, y0), (x1, y1)], width)


# Append cubic segments from start to end degrees, clockwise on screen.
def _arc(path, cx, cy, radius, start, end):
    count = max(1, math.ceil(abs(end - start) / 90))
    step = math.radians(end - start) / count
    handle = 4 / 3 * math.tan(step / 4) * radius
    angle = math.radians(start)
    for _ in range(count):
        c0, s0 = math.cos(angle), math.sin(angle)
        c1, s1 = math.cos(angle + step), math.sin(angle + step)
        path.cubicTo(
            cx + radius * c0 - handle * s0,
            cy + radius * s0 + handle * c0,
            cx + radius * c1 + handle * s1,
            cy + radius * s1 - handle * c1,
            cx + radius * c1,
            cy + radius * s1,
        )
        angle += step


def circle(cx, cy, radius):
    path = pathops.Path()
    path.moveTo(cx + radius, cy)
    _arc(path, cx, cy, radius, 0, 360)
    path.close()
    return path


def arc_line(cx, cy, radius, start, end, width=STROKE):
    path = pathops.Path()
    angle = math.radians(start)
    path.moveTo(cx + radius * math.cos(angle), cy + radius * math.sin(angle))
    _arc(path, cx, cy, radius, start, end)
    return stroked(path, width)


def rounded_rect(x, y, width, height, radius):
    r = min(radius, width / 2, height / 2)
    path = pathops.Path()
    path.moveTo(x + r, y)
    path.lineTo(x + width - r, y)
    _arc(path, x + width - r, y + r, r, -90, 0)
    path.lineTo(x + width, y + height - r)
    _arc(path, x + width - r, y + height - r, r, 0, 90)
    path.lineTo(x + r, y + height)
    _arc(path, x + r, y + height - r, r, 90, 180)
    path.lineTo(x, y + r)
    _arc(path, x + r, y + r, r, 180, 270)
    path.close()
    return path


def outlined(shape, width=STROKE):
    return stroked(shape, width)


# Drop the slivers a cut leaves behind.
def without_specks(path, area):
    kept = pathops.Path()
    for contour in path.contours:
        if abs(contour.area) >= area:
            kept.addPath(contour)
    return kept


# Cross a shape with a diagonal, clear of it on both sides.
def slashed(shape, start=(48, 40), end=(208, 216), width=STROKE):
    clear = line(*start, *end, width + GAP * 2)
    rest = without_specks(cut(shape, clear), STROKE**2 / 2)
    return union(rest, line(*start, *end, width))


# Shrink a shape about the centre until it clears the margin.
def fitted(shape, margin):
    middle = BOX / 2
    reach = max(abs(value - middle) for value in shape.bounds)
    factor = min(1.0, (middle - margin) / reach)
    return place(shape, factor, middle * (1 - factor), middle * (1 - factor))


# SVG path data, with quadratic curves kept as they are.
def to_svg_data(path, digits=2):
    def number(value):
        text = f"{value:.{digits}f}".rstrip("0").rstrip(".")
        return "0" if text in {"-0", ""} else text

    parts = []
    for verb, points in path:
        values = " ".join(number(v) for point in points for v in point)
        letter = {
            pathops.PathVerb.MOVE: "M",
            pathops.PathVerb.LINE: "L",
            pathops.PathVerb.QUAD: "Q",
            pathops.PathVerb.CUBIC: "C",
            pathops.PathVerb.CLOSE: "Z",
        }[verb]
        parts.append(letter + values)
    return "".join(parts)
