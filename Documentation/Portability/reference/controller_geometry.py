#!/usr/bin/env python3
"""Framework-neutral reference implementation of the procedural controllers.

Mirrors Engine/GridGenerator.swift (getLines/getPolys and the nine family
generators). It is deliberately literal: variable names, loop bounds and
mutation order follow the Swift source so it can be diffed against it.

    from controller_geometry import get_lines, get_polys
    lines = get_lines(shape=0, orientation=0, grain=5, size=20)

Coordinates are normalised 0..1 with the origin at the bottom left, after the
`size/62` transform. `simulating_ipad` only affects the vertical stretch used by
several families.
"""

import math

DIRECTIONS = ("left", "right", "up", "down")


# --- primitive helpers -----------------------------------------------------

def _line(x1, y1, x2, y2):
    return ((x1, y1), (x2, y2))


def _rect(x, y, w, h):
    if h == 0:
        return [_line(x, y, x + w, y)]
    if w == 0:
        return [_line(x, y, x, y + h)]
    return [
        _line(x, y, x + w, y),
        _line(x + w, y, x + w, y + h),
        _line(x, y + h, x + w, y + h),
        _line(x, y, x, y + h),
    ]


def _rect_poly(x, y, w, h):
    return [(x, y), (x, y + h), (x + w, y + h), (x + w, y)]


def _rect_with_holes(x, y, w, h, f, s):
    if h == 0:
        return [_line(x, y, x + (w * f), y), _line(x + (w * s), y, x + w, y)]
    if w == 0:
        return [_line(x, y, x, y + (h * f)), _line(x, y + (h * s), x, y + h)]
    return [
        _line(x, y, x + (w * f), y),
        _line(x + (w * s), y, x + w, y),
        _line(x, y + h, x + (w * f), y + h),
        _line(x + (w * s), y + h, x + w, y + h),
        _line(x, y, x, y + (h * f)),
        _line(x, y + (h * s), x, y + h),
        _line(x + w, y, x + w, y + (h * f)),
        _line(x + w, y + (h * s), x + w, y + h),
    ]


def _diamond(x, y, w, h):
    return [
        _line(x + w / 2, y, x + w, y + h / 2),
        _line(x + w, y + h / 2, x + w / 2, y + h),
        _line(x + w / 2, y + h, x, y + h / 2),
        _line(x, y + h / 2, x + w / 2, y),
    ]


def _diamond_poly(x, y, w, h):
    return [(x + w / 2, y), (x + w, y + h / 2), (x + w / 2, y + h), (x, y + h / 2)]


def _diamond_with_holes(x, y, w, h, f, s):
    return (
        _split_lines(x + w / 2, y, x + w, y + h / 2, f, s)
        + _split_lines(x + w, y + h / 2, x + w / 2, y + h, f, s)
        + _split_lines(x + w / 2, y + h, x, y + h / 2, f, s)
        + _split_lines(x, y + h / 2, x + w / 2, y, f, s)
    )


def _octagon(x, y, w, h):
    x0, x1, x2, x3 = x, x + w / 3, x + (2 * w) / 3, x + w
    y0, y1, y2, y3 = y, y + h / 3, y + (2 * h) / 3, y + h
    return [
        _line(x0, y2, x1, y3),
        _line(x1, y3, x2, y3),
        _line(x2, y3, x3, y2),
        _line(x3, y2, x3, y1),
        _line(x3, y1, x2, y0),
        _line(x1, y0, x2, y0),
        _line(x1, y0, x0, y1),
        _line(x0, y1, x0, y2),
    ]


def _octagon_poly(x, y, w, h):
    x0, x1, x2, x3 = x, x + w / 3, x + (2 * w) / 3, x + w
    y0, y1, y2, y3 = y, y + h / 3, y + (2 * h) / 3, y + h
    return [
        (x0, y2), (x1, y3), (x2, y3), (x3, y2),
        (x3, y1), (x2, y0), (x1, y0), (x0, y1),
    ]


def _split_lines(x1, y1, x2, y2, f, s):
    return [
        _line(x1, y1, x1 + (x2 - x1) * f, y1 + (y2 - y1) * f),
        _line(x1 + (x2 - x1) * s, y1 + (y2 - y1) * s, x2, y2),
    ]


def _path(start, seg, directions):
    lines = []
    current = start
    for direction in directions:
        if direction == "left":
            nxt = (current[0] - seg, current[1])
        elif direction == "right":
            nxt = (current[0] + seg, current[1])
        elif direction == "up":
            # The source subtracts for .up (screen coordinates).
            nxt = (current[0], current[1] - seg)
        elif direction == "down":
            nxt = (current[0], current[1] + seg)
        else:
            raise ValueError(direction)
        lines.append((current, nxt))
        current = nxt
    return lines


def _stretch(lines, simulating_ipad):
    mult = 3 / 4 if simulating_ipad else 9 / 16
    offset = (1 - mult) / 2
    return [((a[0], a[1] * mult + offset), (b[0], b[1] * mult + offset)) for a, b in lines]


def _stretch_polys(polys, simulating_ipad):
    mult = 3 / 4 if simulating_ipad else 9 / 16
    offset = (1 - mult) / 2
    return [[(p[0], p[1] * mult + offset) for p in poly] for poly in polys]


def _centre_lines_vertically(lines):
    max_y, min_y = 0.0, 1.0
    for a, b in lines:
        max_y = max(max_y, a[1], b[1])
        min_y = min(min_y, a[1], b[1])
    offset = (1 - (max_y - min_y)) / 2 - min_y
    return [((a[0], a[1] + offset), (b[0], b[1] + offset)) for a, b in lines]


def _centre_polys_vertically(polys):
    max_y, min_y = 0.0, 1.0
    for poly in polys:
        for p in poly:
            max_y = max(max_y, p[1])
            min_y = min(min_y, p[1])
    offset = (1 - (max_y - min_y)) / 2 - min_y
    return [[(p[0], p[1] + offset) for p in poly] for poly in polys]


def _swift_round(value):
    # Swift rounds half away from zero; all inputs here are non-negative.
    return math.floor(value + 0.5)


# --- family generators -----------------------------------------------------

def _square_lines(orientation, grain, simulating_ipad):
    lines = _rect(0, 0, 1, 1)
    seg = 1 / (grain + 2)
    remove = []

    if orientation in (0, 1) and grain > 0:
        h = 1 - 0.125 * grain
        lines = _rect(0, (1 - h) / 2, 1, h)

    if orientation in (2, 3, 4, 5, 6):
        remove.append(0)
        lines.append(_line(0, 0, 0.5 - seg / 2, 0))
        lines.append(_line(0.5 + seg / 2, 0, 1, 0))
    if orientation in (3, 4, 5):
        remove.append(1)
        lines.append(_line(1, 0, 1, 0.5 - seg / 2))
        lines.append(_line(1, 0.5 + seg / 2, 1, 1))
    if orientation in (4, 5, 6):
        remove.append(2)
        lines.append(_line(0, 1, 0.5 - seg / 2, 1))
        lines.append(_line(0.5 + seg / 2, 1, 1, 1))
    if orientation == 5:
        remove.append(3)
        lines.append(_line(0, 0, 0, 0.5 - seg / 2))
        lines.append(_line(0, 0.5 + seg / 2, 0, 1))
    if orientation == 7:
        seg = 1 / (grain + 3)
        lines = [
            _line(0, 0, 1 - seg, 0),
            _line(seg, 1, 1, 1),
            _line(0, 0, 0, 1 - seg),
            _line(1, seg, 1, 1),
        ]
    if orientation == 8:
        seg = 1 / (grain + 3)
        lines = [
            _line(seg, 0, 1 - seg, 0),
            _line(seg, 1, 1 - seg, 1),
            _line(0, seg, 0, 1 - seg),
            _line(1, seg, 1, 1 - seg),
        ]

    return _stretch([l for i, l in enumerate(lines) if i not in remove], simulating_ipad)


def _square_polys(orientation, grain, simulating_ipad):
    if orientation == 0 and grain != 8:
        h = 1 - 0.125 * grain
        return _stretch_polys([_rect_poly(0, (1 - h) / 2, 1, h)], simulating_ipad)
    return []


def _circular_lines(orientation, grain, simulating_ipad):
    lines = []
    on_off = True
    num_segs = grain + 3
    if orientation in (2, 3, 7):
        num_segs = grain * 2 + 6
    if orientation in (4, 5, 8):
        num_segs = grain * 3 + 6
    r = 0.5

    for pos in range(1, num_segs + 1):
        theta = (2 * math.pi) * pos / num_segs
        x1, y1 = 0.5 + r * math.sin(theta), 0.5 + r * math.cos(theta)
        theta2 = (2 * math.pi) * (pos + 1) / num_segs
        x2, y2 = 0.5 + r * math.sin(theta2), 0.5 + r * math.cos(theta2)

        if orientation in (0, 1):
            lines.append(_line(x1, y1, x2, y2))
        elif orientation == 2 and on_off:
            lines.append(_line(x1, y1, x2, y2))
        elif orientation == 3 and on_off:
            lines.append(_line(x1, y1, x2, y2))
            lines.append(_line(x1, y1, 0.5, 0.5))
            lines.append(_line(x2, y2, 0.5, 0.5))
        elif orientation in (4, 5) and on_off and pos < num_segs - 1:
            if orientation == 4:
                lines.append(_line(x1, y1, x2, y2))
            lines.append(_line(x1, y1, 0.5, 0.5))
            lines.append(_line(x2, y2, 0.5, 0.5))
        elif orientation == 6:
            lines.append(_line(0.5, 0.5, x1, y1))
        elif orientation == 7 and on_off:
            theta3 = (2 * math.pi) * (pos + 0.5) / num_segs
            x3, y3 = 0.5 + 0.2 * math.sin(theta3), 0.5 + 0.2 * math.cos(theta3)
            lines.append(_line(x1, y1, x2, y2))
            lines.append(_line(x1, y1, x3, y3))
            lines.append(_line(x2, y2, x3, y3))
        elif orientation == 8 and on_off:
            theta3 = (2 * math.pi) * (pos + 0.5) / num_segs
            x3, y3 = 0.5 + 0.5 * math.sin(theta3), 0.5 + 0.5 * math.cos(theta3)
            x4, y4 = 0.5 + 0.3 * math.sin(theta), 0.5 + 0.3 * math.cos(theta)
            x5, y5 = 0.5 + 0.3 * math.sin(theta2), 0.5 + 0.3 * math.cos(theta2)
            lines.append(_line(x3, y3, x4, y4))
            lines.append(_line(x3, y3, x5, y5))
            lines.append(_line(x4, y4, x5, y5))

        if orientation in (4, 5, 8):
            on_off = pos % 3 == 0
        else:
            on_off = not on_off

    return _stretch(lines, simulating_ipad)


def _circular_polys(orientation, grain, simulating_ipad):
    if orientation in (2, 5, 6):
        return []

    on_off = True
    num_segs = grain + 3
    if orientation in (2, 3, 7):
        num_segs = grain * 2 + 6
    if orientation in (4, 5, 8):
        num_segs = grain * 3 + 6
    r = 0.5

    if orientation == 0:
        poly = []
        for pos in range(1, num_segs + 1):
            theta = (2 * math.pi) * pos / num_segs
            poly.append((0.5 + r * math.sin(theta), 0.5 + r * math.cos(theta)))
        return _stretch_polys([poly], simulating_ipad)

    polys = []
    centre = (0.5, 0.5)
    for pos in range(1, num_segs + 1):
        theta = (2 * math.pi) * pos / num_segs
        p1 = (0.5 + r * math.sin(theta), 0.5 + r * math.cos(theta))
        theta2 = (2 * math.pi) * (pos + 1) / num_segs
        p2 = (0.5 + r * math.sin(theta2), 0.5 + r * math.cos(theta2))

        if orientation == 3 and on_off:
            polys.append([p1, p2, centre])
        elif orientation == 4 and on_off and pos < num_segs - 1:
            polys.append([p1, p2, centre])
        elif orientation == 7 and on_off:
            theta3 = (2 * math.pi) * (pos + 0.5) / num_segs
            p3 = (0.5 + 0.2 * math.sin(theta3), 0.5 + 0.2 * math.cos(theta3))
            polys.append([p1, p2, p3])
        elif orientation == 8 and on_off:
            theta3 = (2 * math.pi) * (pos + 0.5) / num_segs
            p3 = (0.5 + 0.5 * math.sin(theta3), 0.5 + 0.5 * math.cos(theta3))
            p4 = (0.5 + 0.3 * math.sin(theta), 0.5 + 0.3 * math.cos(theta))
            p5 = (0.5 + 0.3 * math.sin(theta2), 0.5 + 0.3 * math.cos(theta2))
            polys.append([p3, p4, p5])

        if orientation in (4, 5, 8):
            on_off = pos % 3 == 0
        else:
            on_off = not on_off

    return _stretch_polys(polys, simulating_ipad)


def _bin_lines(orientation, grain, simulating_ipad):
    lines = []
    num_lines = float(grain + 1)
    a, m, b = 0.2, 0.5, 0.8

    if orientation < 8:
        for line_num in range(0, grain + 2):
            f = line_num / num_lines
            if orientation in (0, 1, 4, 6):
                lines.append(_line(f, a, f, b))
            else:
                lines.append(_line(a, f, b, f))
        if orientation < 6:
            end_lines = [
                _line(0, b, 1, b),
                _line(0, a, 1, a),
                _line(b, 0, b, 1),
                _line(a, 0, a, 1),
                _line(0, m, 1, m),
                _line(m, 0, m, 1),
            ]
            lines.append(end_lines[orientation])
            if orientation == 1:
                lines.append(end_lines[0])
            if orientation == 3:
                lines.append(end_lines[2])
    else:
        num_lines += 1
        for line_num in range(0, grain + 3):
            f = line_num / num_lines
            lines.append(_line(f, 0, f, 1))
            lines.append(_line(0, f, 1, f))

    # No stretch for this family (source returns directly).
    return lines


def _bin_polys(orientation, grain, simulating_ipad):
    return []


def _pachinko_lines(orientation, grain, simulating_ipad):
    num_cols = (grain + 2) * 2
    seg = 1 / (num_cols + 1)
    shift_x = False
    lines = []

    for y in range(0, num_cols + 1):
        x_max = num_cols - 1 if shift_x else num_cols
        for x in range(0, x_max + 1):
            if x % 2 == 0 and y % 2 == 0:
                sx = seg * x + seg if shift_x else seg * x
                sy = seg * y
                if orientation < 4:
                    rect = _rect(sx, sy, seg, seg)
                    if orientation == 2:
                        rect.pop(0)
                    if orientation == 3:
                        rect.pop(2)
                        (ax, ay), (bx, by) = rect[0]
                        rect[0] = ((ax, ay + seg / 2), (bx, by + seg / 2))
                    lines.extend(rect)
                elif orientation == 4:
                    lines.extend(_diamond(sx, sy, seg, seg))
                elif orientation == 5:
                    lines.append(_line(sx, sy + seg / 2, sx + seg, sy + seg / 2))
                    lines.append(_line(sx + seg / 2, sy, sx + seg / 2, sy + seg))
                elif orientation == 6:
                    lines.append(_line(sx, sy, sx + seg, sy + seg))
                    lines.append(_line(sx + seg, sy, sx, sy + seg))
                elif orientation == 7:
                    lines.extend(_octagon(sx, sy, seg, seg))
                elif orientation == 8:
                    lines.append(_line(sx, sy, sx + seg / 2, sy + seg))
                    lines.append(_line(sx + seg, sy, sx + seg / 2, sy + seg))
        if y % 2 == 0:
            shift_x = not shift_x

    return _stretch(lines, simulating_ipad)


def _pachinko_polys(orientation, grain, simulating_ipad):
    if orientation not in (0, 4, 7):
        return []
    num_cols = (grain + 2) * 2
    seg = 1 / (num_cols + 1)
    shift_x = False
    polys = []

    for y in range(0, num_cols + 1):
        x_max = num_cols - 1 if shift_x else num_cols
        for x in range(0, x_max + 1):
            if x % 2 == 0 and y % 2 == 0:
                sx = seg * x + seg if shift_x else seg * x
                sy = seg * y
                if orientation == 0:
                    polys.append(_rect_poly(sx, sy, seg, seg))
                elif orientation == 4:
                    polys.append(_diamond_poly(sx, sy, seg, seg))
                elif orientation == 7:
                    polys.append(_octagon_poly(sx, sy, seg, seg))
        if y % 2 == 0:
            shift_x = not shift_x

    return _stretch_polys(polys, simulating_ipad)


def _step_lines(orientation, grain, simulating_ipad):
    lines = []
    num_steps = float(grain + 3)
    seg = 1 / num_steps
    a, b = 0.2, 0.8
    h_add = (b - a) / math.ceil(num_steps / 2)
    step_height = 0.0
    mid_num = -1.0
    if num_steps % 2 == 0:
        mid_num = float(math.ceil(num_steps / 2))

    for pos in range(0, int(num_steps)):
        if pos < num_steps / 2:
            step_height += h_add
        elif pos != mid_num:
            step_height -= h_add

        if orientation in (0, 1):
            rect = _rect(seg * pos, b - step_height, seg, step_height)
        elif orientation in (2, 3):
            rect = _rect(a, seg * pos, step_height, seg)
        elif orientation in (4, 5):
            rect = _rect(seg * pos, a, seg, b - step_height)
        elif orientation in (6, 7):
            rect = _rect(step_height, seg * pos, b - step_height, seg)
        elif orientation == 8:
            rect = _rect(seg * pos, 0.5 - step_height / 2, seg, step_height)
        else:
            rect = []
        lines.extend(rect)

    return lines


def _step_polys(orientation, grain, simulating_ipad):
    polys = []
    num_steps = float(grain + 3)
    seg = 1 / num_steps
    a, b = 0.2, 0.8
    h_add = (b - a) / math.ceil(num_steps / 2)
    step_height = 0.0
    mid_num = -1.0
    if num_steps % 2 == 0:
        mid_num = float(math.ceil(num_steps / 2))

    for pos in range(0, int(num_steps)):
        if pos < num_steps / 2:
            step_height += h_add
        elif pos != mid_num:
            step_height -= h_add

        if orientation == 0:
            polys.append(_rect_poly(seg * pos, b - step_height, seg, step_height))
        elif orientation == 2:
            polys.append(_rect_poly(a, seg * pos, step_height, seg))
        elif orientation == 4:
            polys.append(_rect_poly(seg * pos, a, seg, b - step_height))
        elif orientation == 6:
            polys.append(_rect_poly(step_height, seg * pos, b - step_height, seg))
        elif orientation == 8:
            polys.append(_rect_poly(seg * pos, 0.5 - step_height / 2, seg, step_height))

    return polys


def _zigzag_lines(orientation, grain, simulating_ipad):
    lines = []
    num_zigs = grain + 1
    seg = 1 / num_zigs
    in_out = 0.1

    if orientation == 4:
        lines.append(_line(0.5 + in_out, 0, 0.5 - in_out, 0))
    elif orientation == 5:
        lines.append(_line(0, 0.5 + in_out, 0, 0.5 - in_out))

    for pos in range(0, num_zigs):
        start = pos * seg
        if orientation == 0:
            lines.append(_line(start, 0.5 - in_out, start + seg / 2, 0.5 + in_out))
            lines.append(_line(start + seg / 2, 0.5 + in_out, start + seg, 0.5 - in_out))
        elif orientation == 1:
            lines.append(_line(start + seg / 4, 0.5 - in_out, start + seg / 2, 0.5 + in_out))
            lines.append(_line(start + seg / 2, 0.5 + in_out, start + seg * 0.75, 0.5 - in_out))
        elif orientation == 2:
            lines.append(_line(0.5 - in_out, start, 0.5 + in_out, start + seg / 2))
            lines.append(_line(0.5 + in_out, start + seg / 2, 0.5 - in_out, start + seg))
        elif orientation == 3:
            lines.append(_line(0.5 - in_out, start + seg / 4, 0.5 + in_out, start + seg / 2))
            lines.append(_line(0.5 + in_out, start + seg / 2, 0.5 - in_out, start + seg * 0.75))
        elif orientation == 4:
            lines.append(_line(0.5 - in_out, start, 0.5 - in_out, start + seg / 2))
            lines.append(_line(0.5 - in_out, start + seg / 2, 0.5 + in_out, start + seg / 2))
            lines.append(_line(0.5 + in_out, start + seg / 2, 0.5 + in_out, start + seg))
            lines.append(_line(0.5 + in_out, start + seg, 0.5 - in_out, start + seg))
        elif orientation == 5:
            lines.append(_line(start, 0.5 - in_out, start + seg / 2, 0.5 - in_out))
            lines.append(_line(start + seg / 2, 0.5 - in_out, start + seg / 2, 0.5 + in_out))
            lines.append(_line(start + seg / 2, 0.5 + in_out, start + seg, 0.5 + in_out))
            lines.append(_line(start + seg, 0.5 + in_out, start + seg, 0.5 - in_out))
        elif orientation == 6:
            lines.append(_line(start, 0.75 - in_out, start + seg / 2, 0.75 + in_out))
            lines.append(_line(start + seg / 2, 0.75 + in_out, start + seg, 0.75 - in_out))
            lines.append(_line(start, 0.25 + in_out, start + seg / 2, 0.25 - in_out))
            lines.append(_line(start + seg / 2, 0.25 - in_out, start + seg, 0.25 + in_out))
        elif orientation == 7:
            lines.append(_line(start, 0.25 - in_out, start + seg / 2, 0.25 + in_out))
            lines.append(_line(start + seg / 2, 0.25 + in_out, start + seg, 0.25 - in_out))
            lines.append(_line(start, 0.75 + in_out, start + seg / 2, 0.75 - in_out))
            lines.append(_line(start + seg / 2, 0.75 - in_out, start + seg, 0.75 + in_out))
        elif orientation == 8:
            lines.append(_line(start, 0.25 - in_out, start + seg / 2, 0.25 + in_out))
            lines.append(_line(start + seg / 2, 0.25 + in_out, start + seg, 0.25 - in_out))
            lines.append(_line(start, 0.75 - in_out, start + seg / 2, 0.75 + in_out))
            lines.append(_line(start + seg / 2, 0.75 + in_out, start + seg, 0.75 - in_out))

    return lines


def _zigzag_polys(orientation, grain, simulating_ipad):
    return []


def _maze_lines(orientation, grain, simulating_ipad):
    lines = []

    if orientation in (0, 1):
        num_zigs = 5.0
        num_lines = float(grain + 2)
        in_out = (1 / num_lines) * 1.2
        y_movement = (1 - in_out) / (num_lines - 1)
        seg = (1 / num_zigs) * 0.5
        for line_num in range(0, int(num_lines)):
            y_pos = y_movement * line_num
            for seg_num in range(0, int(num_zigs)):
                s = float(seg_num)
                if orientation == 0:
                    lines.append(_line(s * seg * 2, y_pos, (s * seg * 2) + seg, y_pos + in_out))
                    lines.append(_line((s * seg * 2) + seg, y_pos + in_out, (s * seg * 2) + (2 * seg), y_pos))
                else:
                    lines.append(_line(y_pos, s * seg * 2, y_pos + in_out, (s * seg * 2) + seg))
                    lines.append(_line(y_pos + in_out, (s * seg * 2) + seg, y_pos, (s * seg * 2) + (2 * seg)))
        return lines

    if orientation == 2:
        seg = 1 / (grain + 5)
        steps = []
        top = ["right"] * (grain + 3)
        left = ["down"] * (grain + 4)
        right = ["down"] * (grain + 3)
        bottom = ["right"] * (grain + 4)
        for _ in range(0, grain + 4):
            steps.append("right")
            steps.append("down")
        lines.extend(_path((0, seg), seg, steps))
        steps.pop(0)
        steps.pop()
        lines.extend(_path((seg * 2, 0), seg, steps))
        lines.extend(_path((seg * 2, 0), seg, top))
        lines.extend(_path((1, 0), seg, right))
        lines.extend(_path((0, 1), seg, bottom))
        lines.extend(_path((0, seg), seg, left))
        return lines

    if orientation in (3, 4):
        stretch = grain > 4
        g = grain % 5
        square_size = 1 / (g + 3)
        for x in range(0, g + 3):
            for y in range(0, g + 3):
                f, s = 0.33, 0.66
                hole_width = (s - f) / (g + 2)
                if hole_width < 0.05:
                    h = 0.05 * (g + 2)
                    f = 1 - (h / (1 / (grain + 2)))
                    s = 1 - f
                if orientation == 3:
                    lines.extend(_rect_with_holes(x * square_size, y * square_size, square_size, square_size, f, s))
                else:
                    lines.extend(_diamond_with_holes(x * square_size, y * square_size, square_size, square_size, f, s))
        if stretch:
            lines = _stretch(lines, simulating_ipad)
        return lines

    if orientation == 5:
        g = float(grain) if grain < 6 else float(grain - 3)
        mult = 3 / 4 if simulating_ipad else 9 / 16
        square_size = 1 / (g + 2)
        y_add = square_size * mult
        # The source writes 4/3 and 16/9 as integer literals, so this is 1.
        ratio = 1
        for x in range(0, int(g + 1) + 1):
            for y in range(0, int(_swift_round((g + 1) * ratio)) + 1):
                if grain < 6 or (x % 2 != y % 2):
                    lines.extend(_octagon(
                        x / (g + 2) + square_size / 5,
                        y * y_add + square_size / 5,
                        square_size * 0.6,
                        square_size * 0.6 * mult,
                    ))
        return _centre_lines_vertically(lines)

    if orientation == 6:
        y = 0.0
        seg = 1 / (grain + 2)
        for pos in range(0, grain + 2):
            if pos % 2 == 0:
                lines.append(_line(0, y, 0.7, y + seg))
            else:
                lines.append(_line(0.3, y + seg, 1, y))
            y += seg
        return lines

    if orientation == 7:
        seg = 1 / (grain + 1)
        lines.append(_line(0, 0, 1, 1))
        if grain > 0:
            for pos in range(1, grain + 1):
                seg_pos = seg * pos
                lines.append(_line(0, seg_pos, 1 - seg_pos, 1))
                lines.append(_line(seg_pos, 0, 1, 1 - seg_pos))
        return lines

    if orientation == 8:
        seg = 1 / (grain + 1)
        lines.append(_line(0, 1, 1, 0))
        if grain > 0:
            for pos in range(1, grain + 1):
                seg_pos = seg * pos
                lines.append(_line(0, 1 - seg_pos, 1 - seg_pos, 0))
                lines.append(_line(seg_pos, 1, 1, seg_pos))
        return lines

    return lines


def _maze_polys(orientation, grain, simulating_ipad):
    if orientation == 2:
        seg = 1 / (grain + 5)
        polys = []
        for i in range(0, grain + 4):
            f = i * seg
            polys.append(_rect_poly(f, f + seg, seg, 1 - f - seg))
            if i > 0:
                polys.append(_rect_poly(f + seg, 0, seg, f))
        return polys

    if orientation == 5:
        g = float(grain) if grain < 6 else float(grain - 3)
        mult = 3 / 4 if simulating_ipad else 9 / 16
        square_size = 1 / (g + 2)
        y_add = square_size * mult
        ratio = 1
        polys = []
        for x in range(0, int(g + 1) + 1):
            for y in range(0, int(_swift_round((g + 1) * ratio)) + 1):
                if grain < 6 or (x % 2 != y % 2):
                    polys.append(_octagon_poly(
                        x / (g + 2) + square_size / 5,
                        y * y_add + square_size / 5,
                        square_size * 0.6,
                        square_size * 0.6 * mult,
                    ))
        return _centre_polys_vertically(polys)

    return []


def _segregation_lines(orientation, grain, simulating_ipad):
    lines = []

    if orientation in (0, 1):
        add_on = 0.03
        offset = (9 - grain) * add_on
        f, s = 0.5 - offset, 0.5 + offset
        if orientation == 0:
            lines.extend(_split_lines(0, 0.5, 1, 0.5, f, s))
            lines.append(_line(0, 0, 0, 1))
            lines.append(_line(1, 0, 1, 1))
        else:
            lines.extend(_split_lines(0.5, 0, 0.5, 1, f, s))
            lines.append(_line(0, 0, 1, 0))
            lines.append(_line(0, 1, 1, 1))

    if orientation in (2, 3):
        add_on = 0.025
        f = 0.2 + (add_on * (grain + 1))
        w = 1 - (2 * f)
        lines.extend(_stretch(_octagon(f, f, w, w), simulating_ipad))
        y1 = lines[5][1][1]
        y2 = lines[0][1][1]
        lines.pop(2)
        lines.pop(5)
        if orientation == 2:
            lines.append(_line(0, 0, 0, 1))
            lines.append(_line(1, 0, 1, 1))
            lines.extend(_split_lines(0, 0.5, 1, 0.5, f, 1 - f))
        else:
            lines.append(_line(0, 0, 1, 0))
            lines.append(_line(0, 1, 1, 1))
            lines.extend(_split_lines(0.5, 0, 0.5, 1, y1, y2))

    if orientation == 4:
        offset = (9 - grain) * 0.045
        f, s = 0.5 - offset, 0.5 + offset
        lines.extend(_split_lines(0, 0.5, 0.5, 0.5, f, s))
        lines.extend(_split_lines(0.5, 0.5, 1, 0.5, f, s))
        lines.extend(_split_lines(0.5, 0, 0.5, 0.5, f, s))
        lines.extend(_split_lines(0.5, 0.5, 0.5, 1, f, s))

    if orientation == 5:
        offset = grain * 0.045
        lines.extend(_split_lines(offset, 1 - offset, 0.5, offset, 0.4, 0.6))
        lines.extend(_split_lines(0.5, offset, 1 - offset, 1 - offset, 0.4, 0.6))
        lines.extend(_split_lines(1 - offset, 1 - offset, offset, 1 - offset, 0.4, 0.6))
        lines = _stretch(lines, simulating_ipad)
        lines.append(_line(0, 1, lines[0][0][0], lines[0][0][1]))
        lines.append(_line(lines[2][0][0], lines[2][0][1], 0.5, 0))
        lines.append(_line(lines[4][0][0], lines[4][0][1], 1, 1))

    if orientation == 6:
        num_segs = grain + 2
        for pos in range(0, num_segs):
            theta = (2 * math.pi) * pos / num_segs
            lines.append(_line(0.5, 0.5, 0.5 + 0.5 * math.sin(theta), 0.5 + 0.5 * math.cos(theta)))

    if orientation in (7, 8):
        offset = (9 - grain) * 0.03
        f, s = 0.5 - offset, 0.5 + offset
        if orientation == 7:
            lines.extend(_split_lines(0, 0.5, 1, 0.5, f, s))
            lines.append(_line(0, 0, 0, 1))
            lines.append(_line(1, 0, 1, 1))
            y_off = 0.3
            x_off = 0.1 + grain * 0.03
            lines.append(_line(f, 0.5, f - x_off, 0.5 + y_off))
            lines.append(_line(f, 0.5, f - x_off, 0.5 - y_off))
            lines.append(_line(s, 0.5, s + x_off, 0.5 + y_off))
            lines.append(_line(s, 0.5, s + x_off, 0.5 - y_off))
        else:
            lines.extend(_split_lines(0.5, 0, 0.5, 1, f, s))
            lines.append(_line(0, 0, 1, 0))
            lines.append(_line(0, 1, 1, 1))
            y_off = 0.3
            x_off = 0.1 + grain * 0.03
            lines.append(_line(0.5, f, 0.5 + y_off, f - x_off))
            lines.append(_line(0.5, f, 0.5 - y_off, f - x_off))
            lines.append(_line(0.5, s, 0.5 + y_off, s + x_off))
            lines.append(_line(0.5, s, 0.5 - y_off, s + x_off))

    return lines


def _segregation_polys(orientation, grain, simulating_ipad):
    return []


def _container_lines(orientation, grain, simulating_ipad):
    lines = []

    if orientation == 0:
        lx = 0.33 - grain * 0.03
        rx = 0.66 + grain * 0.03
        lines.append(_line(0, 0, lx, 1))
        lines.append(_line(lx, 1, rx, 1))
        lines.append(_line(rx, 1, 1, 0))

    if orientation == 1:
        num_segs = 35
        first = int(num_segs * 0.25)
        last = int(num_segs * 0.75)
        m = 1 - grain / 10
        top_y, bottom_y = 0.0, 1.0
        arc = []
        for pos in range(first, last + 1):
            theta = (2 * math.pi) * pos / num_segs
            x1, y1 = 0.5 + 0.5 * math.sin(theta), (0.5 - 0.5 * math.cos(theta)) * m
            theta2 = (2 * math.pi) * (pos + 1) / num_segs
            x2, y2 = 0.5 + 0.5 * math.sin(theta2), (0.5 - 0.5 * math.cos(theta2)) * m
            arc.append(_line(x1, y1, x2, y2))
            top_y = max(top_y, y1, y2)
            bottom_y = min(bottom_y, y1, y2)
        move_by = 0.5 - ((top_y - bottom_y) / 2) - bottom_y
        lines.extend(((a[0], a[1] + move_by), (b[0], b[1] + move_by)) for a, b in arc)

    if orientation == 2:
        num_segs = 25
        if grain % 3 == 0:
            first, last = int(num_segs * 0.15) - 3, int(num_segs * 0.85) + 3
        elif grain % 3 == 1:
            first, last = int(num_segs * 0.15) - 2, int(num_segs * 0.85) + 2
        else:
            first, last = int(num_segs * 0.15) - 1, int(num_segs * 0.85) + 1
        g = grain if grain % 3 == 0 else (grain - 1 if grain % 3 == 1 else grain - 2)
        m = 1 - g / 10
        top_y, bottom_y = 0.0, 1.0
        arc = []
        for pos in range(first, last + 1):
            theta = (2 * math.pi) * pos / num_segs
            x1, y1 = 0.5 + 0.5 * math.sin(theta), (0.5 - 0.5 * math.cos(theta)) * m
            theta2 = (2 * math.pi) * (pos + 1) / num_segs
            x2, y2 = 0.5 + 0.5 * math.sin(theta2), (0.5 - 0.5 * math.cos(theta2)) * m
            arc.append(_line(x1, y1, x2, y2))
            top_y = max(top_y, y1, y2)
            bottom_y = min(bottom_y, y1, y2)
        move_by = 0.5 - ((top_y - bottom_y) / 2) - bottom_y
        lines.extend(((a[0], a[1] + move_by), (b[0], b[1] + move_by)) for a, b in arc)

    if orientation == 3:
        seg = 0.5 - grain * 0.06
        lines.append(_line(seg, 0, 0, 1))
        lines.append(_line(0, 1, 1, 1))
        lines.append(_line(1, 1, 1 - seg, 0))

    if orientation == 4:
        seg = 0.5 - (grain + 2) * 0.03
        neck_height = 0.5 - ((1 - (grain + 1)) * 0.04)
        lines.append(_line(seg, 0, seg, 1 - neck_height))
        lines.append(_line(seg, 1 - neck_height, 0, 1 - neck_height))
        lines.append(_line(0, 1 - neck_height, 0, 1))
        lines.append(_line(0, 1, 1, 1))
        lines.append(_line(1, 1, 1, 1 - neck_height))
        lines.append(_line(1, 1 - neck_height, 1 - seg, 1 - neck_height))
        lines.append(_line(1 - seg, 1 - neck_height, 1 - seg, 0))

    if orientation == 5:
        num_segs = 45
        first = grain + 1
        last = num_segs - (grain + 2)
        top_y, bottom_y = 0.0, 1.0
        arc = []
        for pos in range(first, last + 1):
            theta = (2 * math.pi) * pos / num_segs
            x1, y1 = 0.5 + 0.5 * math.sin(theta), 0.5 - 0.5 * math.cos(theta)
            theta2 = (2 * math.pi) * (pos + 1) / num_segs
            x2, y2 = 0.5 + 0.5 * math.sin(theta2), 0.5 - 0.5 * math.cos(theta2)
            arc.append(_line(x1, y1, x2, y2))
            top_y = max(top_y, y1, y2)
            bottom_y = min(bottom_y, y1, y2)
        p1 = arc[0][0]
        p2 = arc[-1][1]
        neck_length = 0.2
        arc.append(_line(p1[0], p1[1], p1[0], p1[1] - neck_length))
        arc.append(_line(p2[0], p2[1], p2[0], p2[1] - neck_length))
        top_y = max(top_y, p1[1] - neck_length)
        bottom_y = min(bottom_y, p1[1] - neck_length)
        move_by = 0.5 - ((top_y - bottom_y) / 2) - bottom_y
        shifted = [((a[0], a[1] + move_by), (b[0], b[1] + move_by)) for a, b in arc]
        lines = _stretch(shifted, simulating_ipad)

    if orientation == 6:
        seg = 0.5 - (grain + 2) * 0.03
        lines.append(_line(0, 0, seg, 0))
        lines.append(_line(seg, 0, seg, 1))
        lines.append(_line(seg, 1, 1 - seg, 1))
        lines.append(_line(1 - seg, 1, 1 - seg, 0))
        lines.append(_line(1 - seg, 0, 1, 0))

    if orientation == 7:
        seg = 0.5 - (grain + 2) * 0.03
        lines.append(_line(seg, 0, 0, 0.5))
        lines.append(_line(0, 0.5, 0.5, 1))
        lines.append(_line(0.5, 1, 1, 0.5))
        lines.append(_line(1, 0.5, 1 - seg, 0))

    if orientation == 8:
        num_segs = 31
        first = grain + 2
        last = num_segs - (grain + 3)
        arc = []
        for pos in range(first, last + 1):
            theta = (2 * math.pi) * pos / num_segs
            x1, y1 = 0.5 + 0.5 * math.sin(theta), 0.5 - 0.5 * math.cos(theta)
            theta2 = (2 * math.pi) * (pos + 1) / num_segs
            x2, y2 = 0.5 + 0.5 * math.sin(theta2), 0.5 - 0.5 * math.cos(theta2)
            arc.append(_line(x1, y1, x2, y2))
        arc = _stretch(arc, simulating_ipad)
        biggest_y, least_y = 0.0, 1.0
        for a, b in arc:
            biggest_y = max(biggest_y, a[1], b[1])
            least_y = min(least_y, a[1], b[1])
        neck_length = 0.5
        biggest_y -= least_y
        add_on = (1 - (biggest_y + neck_length)) / 2
        lines.extend(_line(a[0], a[1] - least_y + add_on, b[0], b[1] - least_y + add_on) for a, b in arc)
        lines.append(_line(0.5, biggest_y + add_on, 0.5, biggest_y + neck_length + add_on))
        lines.append(_line(0.25, biggest_y + neck_length + add_on, 0.75, biggest_y + neck_length + add_on))

    return lines


def _container_polys(orientation, grain, simulating_ipad):
    return []


# --- dispatch and packaging -------------------------------------------------

_LINES = [
    _square_lines, _circular_lines, _bin_lines, _pachinko_lines,
    _step_lines, _zigzag_lines, _maze_lines, _segregation_lines, _container_lines,
]
_POLYS = [
    _square_polys, _circular_polys, _bin_polys, _pachinko_polys,
    _step_polys, _zigzag_polys, _maze_polys, _segregation_polys, _container_polys,
]


def family_lines(shape, orientation, grain, simulating_ipad=False):
    if not 0 <= shape <= 8:
        raise ValueError(f"shape out of range: {shape}")
    if not 0 <= orientation <= 8:
        raise ValueError(f"orientation out of range: {orientation}")
    if not 0 <= grain <= 8:
        raise ValueError(f"grain out of range: {grain}")
    return _LINES[shape](orientation, grain, simulating_ipad)


def family_polys(shape, orientation, grain, simulating_ipad=False):
    return _POLYS[shape](orientation, grain, simulating_ipad)


def _size(points, size):
    scale = size / 62
    margin = (1 - scale) * 0.5
    return [(margin + p[0] * scale, margin + p[1] * scale) for p in points]


def get_lines(shape, orientation, grain, size, simulating_ipad=False):
    """Lines after the gridSize transform, matching getLines(controllerPack: 1, ...)."""
    return [
        (_size([a], size)[0], _size([b], size)[0])
        for a, b in family_lines(shape, orientation, grain, simulating_ipad)
    ]


def get_polys(shape, orientation, grain, size, simulating_ipad=False):
    """Polygons after the gridSize transform, matching getPolys(controllerPack: 1, ...)."""
    return [_size(poly, size) for poly in family_polys(shape, orientation, grain, simulating_ipad)]


def get_bounding_box(shape, orientation, grain, size, reflection, screen_size, simulating_ipad=False):
    """Pack 1 bounds, matching GridGenerator.getBoundingBox.

    Call with screen_size = scene_size * 0.5 and use_icon_size semantics, i.e.
    the half-size scene, as the loader does.
    """
    lines = get_lines(shape, orientation, grain, size, simulating_ipad)
    max_x, min_x = 0.0, 1.0
    max_y, min_y = 0.0, 1.0
    for a, b in lines:
        max_x = max(max_x, a[0], b[0])
        max_y = max(max_y, a[1], b[1])
        min_x = min(min_x, a[0], b[0])
        min_y = min(min_y, a[1], b[1])
    width, height = screen_size[0], screen_size[1]
    rect = (min_x * width, min_y * height, (max_x - min_x) * width, (max_y - min_y) * height)
    if reflection > 1:
        # CGAffineTransform(rotationAngle: pi/2) applied to a CGRect: the
        # rotated box is ( -y - h, x, h, w ).
        x, y, w, h = rect
        rect = (-y - h, x, h, w)
    return rect


if __name__ == "__main__":
    import json
    import sys

    shape, orientation, grain, size = (int(v) for v in sys.argv[1:5])
    print(json.dumps({
        "lines": get_lines(shape, orientation, grain, size),
        "polys": get_polys(shape, orientation, grain, size),
    }))
