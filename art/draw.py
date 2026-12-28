#!/usr/bin/env python3
"""Berzerk core card, 258 x 108: the lit marquee on the wall, two robots on the floor.

  python3 draw.py [card.png]
"""
import math, os, sys
from PIL import Image, ImageChops, ImageDraw, ImageFilter

W, H, S = 258, 108, 8          # S: supersampling of the chrome strokes
L = (0, 36, 72, 109, 145, 182, 218, 255)
BAYER = ((0, 8, 2, 10), (12, 4, 14, 6), (3, 11, 1, 9), (15, 7, 13, 5))

def C(r, g, b): return (L[r], L[g], L[b])          # a colour in Next levels, 0 to 7
def lev(c): return tuple(min(7, max(0, round(v * 7 / 255))) for v in c)
def dith(x, y, t): return t * 16 > BAYER[y % 4][x % 4] + .5
def ramp(stops, x, y, t):
    """Ordered dither between neighbours of a list of colours, t from 0 to 1."""
    t = min(.9999, max(0, t)) * (len(stops) - 1)
    i = int(t)
    return stops[i + 1] if dith(x, y, t - i) else stops[i]

im = Image.new('RGB', (W, H))
px = im.load()

# ---------------------------------------------------------------- wall and floor
BX0, BY0, BX1, BY1 = 13, 3, 244, 67                # outside of the light box
WALL, FLOOR = C(1, 1, 3), C(0, 0, 2)
GLOW = [WALL, C(2, 1, 3), C(3, 1, 3), C(4, 2, 3), C(5, 3, 3)]
for y in range(H):
    for x in range(W):
        if y < 82:
            dx, dy = max(BX0 - x, x - BX1, 0), max(BY0 - y, y - BY1, 0)
            t = 1 - math.hypot(dx, dy) / 11
            # the orange half of the picture throws the most light
            t *= .45 + .55 * min(1, max(0, (y - 12) / 40))
            px[x, y] = ramp(GLOW, x, y, t * .95)
        else:
            # light from the box, spilled on the floor
            t = 1 - math.hypot((x - 128.5) / 105, (y - 82) / 12)
            px[x, y] = ramp([FLOOR, C(1, 0, 2), C(2, 0, 2)], x, y, t * .8)

# ---------------------------------------------------------------- the light box
d = ImageDraw.Draw(im)
def rect(x0, y0, x1, y1, c): d.rectangle((x0, y0, x1, y1), fill=c)
for hx in (52, 204):                               # hanger straps
    rect(hx, 0, hx + 1, BY0, C(4, 4, 5)); rect(hx + 2, 0, hx + 2, BY0, C(1, 1, 2))
rect(BX0, BY0, BX1, BY1, C(0, 0, 0))
rect(BX0 + 1, BY0 + 1, BX1 - 1, BY1 - 1, C(2, 2, 3))
rect(BX0 + 1, BY0 + 1, BX1 - 1, BY0 + 1, C(5, 5, 6))
rect(BX0 + 1, BY0 + 1, BX0 + 1, BY1 - 1, C(4, 4, 5))
rect(BX0 + 2, BY1 - 1, BX1 - 1, BY1 - 1, C(1, 1, 1))
rect(BX1 - 1, BY0 + 2, BX1 - 1, BY1 - 1, C(1, 1, 1))
rect(BX0 + 3, BY0 + 3, BX1 - 3, BY1 - 3, C(0, 0, 0))
AX0, AY0, AX1, AY1 = BX0 + 4, BY0 + 4, BX1 - 4, BY1 - 4    # the artwork
HORIZON = 33

PLAIN = [C(7, 5, 1), C(7, 4, 0), C(7, 3, 0), C(7, 2, 0), C(6, 1, 0), C(6, 0, 0)]
for y in range(AY0, AY1 + 1):
    for x in range(AX0, AX1 + 1):
        if y < HORIZON: px[x, y] = C(0, 0, 0)
        else: px[x, y] = ramp(PLAIN, x, y, (y - HORIZON) / (AY1 - HORIZON + 4))
lines = Image.new('1', (W, H), 0)                  # the grid on the plain
ld = ImageDraw.Draw(lines)
for y in (35, 38, 43, 51): ld.line((AX0, y, AX1, y), fill=1)
for k in range(-6, 7):                           # all to one vanishing point
    ld.line((128 + k * 11, HORIZON + 1, 128 + k * 38, AY1 + 1), fill=1)
lp = lines.load()
for y in range(HORIZON + 1, AY1 + 1):
    for x in range(AX0, AX1 + 1):
        if lp[x, y]: px[x, y] = C(6, 3, 0) if y < 40 else C(5, 1, 0) if y < 52 else C(4, 0, 0)
STARS = [(20,10,2),(26,19,1),(22,28,2),(31,8,1),(44,9,2),(60,8,1),(80,9,1),(97,8,2),(118,9,1),(139,8,1),(158,9,2),
         (177,8,1),(196,9,1),(212,8,2),(228,10,1),(237,14,2),(234,24,1),(239,29,1),(48,18,1),(71,17,2),(92,18,1),
         (112,17,1),(127,18,2),(147,17,1),(170,18,1),(185,17,2),(204,18,1),(45,28,1),(86,28,1),(136,27,1),(153,28,1),
         (184,27,1),(213,28,2)]
for x, y, m in STARS: px[x, y] = C(7, 7, 7) if m == 2 else C(4, 4, 5)

# ---------------------------------------------------------------- chrome lettering
HW = 2                                             # half the stroke width
def arc(cx, cy, r, a0, a1, n=28, ry=None):
    ry = ry or r
    return [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             cy + ry * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]

def stroke(pts):
    """A mitred band along pts, as a mask S times the size of the card."""
    m = Image.new('L', (W * S, H * S), 0)
    dr = ImageDraw.Draw(m)
    nrm = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        n = math.hypot(x1 - x0, y1 - y0); nrm.append((-(y1 - y0) / n, (x1 - x0) / n))
    side = [[], []]
    for i, (x, y) in enumerate(pts):
        a, b = nrm[max(0, i - 1)], nrm[min(i, len(nrm) - 1)]
        mx, my = a[0] + b[0], a[1] + b[1]
        k = 2 * HW / max(.6, mx * mx + my * my)
        side[0].append((x + mx * k, y + my * k)); side[1].append((x - mx * k, y - my * k))
    for i in range(len(pts) - 1):
        q = [side[0][i], side[0][i + 1], side[1][i + 1], side[1][i]]
        dr.polygon([(px_ * S, py_ * S) for px_, py_ in q], fill=255)
    return m

T, U, M, B = 13, 23, 32, 43                        # centre lines: track, letter top, waist, base
BL, BR, O = 50, 54, 61                             # inner track left and right, outer track
under = [
    # the big track: tail, left end, top, right end, up the second R's leg, E bar and stem
    [(131, O)] + arc(50, (T + O) / 2, 24, 90, 270) + arc(208, (T + O) / 2, 24, -90, 90)
        + [(197, O), (174, 34)] + arc(174, 27.5, 5, 60, -90, 14, 4.5) + [(145, U), (145, B), (157, B)],
    # inner track: B's bowls, left end, and the stem of the first R
    [(99, 29), (99, BL)] + arc(50, (U + BL) / 2, 13.5, 90, 270) + arc(62, 27.5, 5, -90, 60, 14, 4.5)
        + [(60, 33)] + arc(63, 38, 5, -40, 90, 14) + [(52, B), (52, 29)],
    # first E, over the top into the first R, down its leg to the tail
    [(90, B), (77, B), (77, U)] + arc(109, 27.5, 5, -90, 60, 14, 4.5) + [(107, 33.5), (131, O)],
    [(77, M), (88, M)], [(145, M), (155, M)],
    [(166, 29), (166, B + 2)], [(189, U - 2), (189, B + 2)],
]
over = [
    # Z, along the base and round the right end into the K
    [(121, U), (133, U), (121, BR)] + arc(207, (U + BR) / 2, 15.5, 90, -90) + [(200, U), (193.6, 32.5)],
]
KLEG = [(200, U), (193.6, 32.5), (208.5, 51)]             # cut off level with the other letters
TAIL = [(127, O - 2), (133, O - 2), (145, O + 2), (127, O + 2)]      # the tail ends in a point

def chrome(x, y, edge):
    """The colour of the metal: red sky, white haze, dark horizon, blue, white ground."""
    if y < 21 + 5:
        red = y <= 19 or y >= 21
        c = C(6, 0, 0) if red else C(7, 5, 5)
        if edge: c = C(7, 5, 5)
        if y == 25: c = C(7, 6, 6)
    elif y < 30: c = C(7, 7, 7)
    elif y < 32: c = C(5, 6, 7) if not edge else C(7, 7, 7)
    elif y < 35: c = C(1, 1, 2) if not edge else C(6, 6, 7)
    elif y < 37: c = C(1, 2, 5) if not edge else C(6, 6, 7)
    elif y < 40: c = C(2, 4, 7) if not edge else C(6, 7, 7)
    elif y < 42: c = C(6, 7, 7)
    else:
        c = C(7, 7, 7)
        for y0, y1 in ((41, 44), (48, 51), (52, 55), (59, 62)):
            # each bar along the bottom has a shaded lower half and dark ripples
            if y0 <= y <= y1:
                w = math.sin(x * .33 + y0) + math.sin(x * .19 + y0 * 2)
                if y == y1: c = C(3, 4, 6)
                elif y == y1 - 1 and w > .1: c = C(1, 1, 3) if w > .7 else C(4, 5, 7)
                elif y == y1 - 2 and w > 1.45: c = C(2, 3, 5)
    return c

def lay(strokes, extra=(), cut=()):
    m = Image.new('L', (W * S, H * S), 0)
    for p in extra: ImageDraw.Draw(m).polygon([(x * S, y * S) for x, y in p], fill=255)
    for s in strokes: m = ImageChops.lighter(m, stroke(s))
    for s in cut:
        n = stroke(s)
        n.paste(0, (0, (B + 2) * S, W * S, H * S))
        m = ImageChops.lighter(m, n)
    small = m.resize((W, H), Image.BOX)
    fat = m.filter(ImageFilter.MaxFilter(2 * S + 1)).resize((W, H), Image.BOX)
    core = m.filter(ImageFilter.MinFilter(2 * S - 1)).resize((W, H), Image.BOX)
    a, f, k = small.load(), fat.load(), core.load()
    for y in range(AY0, AY1 + 1):
        for x in range(AX0, AX1 + 1):
            if f[x, y] < 40: continue
            base = px[x, y]
            t = min(1, f[x, y] / 160)
            base = tuple(v * (1 - t) for v in base)
            t = a[x, y] / 255 if a[x, y] > 40 else 0
            col = chrome(x, y, k[x, y] < 128)
            px[x, y] = C(*lev(tuple(b * (1 - t) + c * t for b, c in zip(base, col))))
lay(under, [TAIL])
crossing = {(x, y): px[x, y] for y in range(47, 60) for x in range(172, 204)
            if abs((x + .5) - (174 + (y + .5 - 34) * 23 / 27)) < 4.2}
lay(over, cut=[KLEG])
for p, c in crossing.items(): px[p] = c            # the R's leg passes in front of the Z's base

# STERN, in dots, low on the plain
GLYPH = {'S': ('###', '#..', '###', '..#', '###'), 'T': ('###', '.#.', '.#.', '.#.', '.#.'),
         'E': ('###', '#..', '##.', '#..', '###'), 'R': ('##.', '#.#', '##.', '#.#', '#.#'),
         'N': ('#..#', '##.#', '#.##', '#..#', '#..#')}
x0 = 153
for ch in 'STERN':
    for j, row in enumerate(GLYPH[ch]):
        for i, v in enumerate(row):
            if v == '#': px[x0 + i, 58 + j] = C(2, 0, 0)
    x0 += len(GLYPH[ch][0]) + 1

# ---------------------------------------------------------------- robots
BOT = ('..####..', '.######.', '########', '#.####.#', '#.####.#', '#.####.#', '..####..', '..####..',
       '..#..#..', '..#..#..', '.##..##.')
def robot(rx, ry, face):
    Z = 3
    on = {(i * Z + a, j * Z + b) for j, r in enumerate(BOT) for i, v in enumerate(r) if v == '#'
          for a in range(Z) for b in range(Z)}
    w, h = 8 * Z, len(BOT) * Z
    for y in range(-3, 5):                         # shadow on the floor
        for x in range(-9, w + 9):
            t = 1.25 - math.hypot((x - w / 2 - 1.5) / 17, (y - .5) / 3.6)
            X, Y = rx + x, ry + h + y - 1
            if 82 <= Y < 95 and dith(X, Y, t): px[X, Y] = C(0, 0, 0)
    for x, y in on:                                # dark outline
        for a in (-1, 0, 1):
            for b in (-1, 0, 1):
                if (x + a, y + b) not in on: px[rx + x + a, ry + y + b] = C(0, 0, 0)
    for x, y in on:
        up, dn = (x, y - 1) not in on, (x, y + 1) not in on
        lf, rt = (x - 1, y) not in on, (x + 1, y) not in on
        c = C(7, 5, 0)
        if x in (15, 16) or y > 23: c = C(6, 4, 0)  # the body turns away from the light
        if y in (10, 19) and 7 < x < 16: c = C(5, 3, 0)      # plate seams
        if y in (11, 20) and 7 < x < 15: c = C(7, 6, 1)
        if rt or dn: c = C(5, 3, 0)
        if up or lf: c = C(7, 7, 3)
        if (up and rt) or (lf and dn): c = C(7, 5, 0)
        px[rx + x, ry + y] = c
    for x in range(8, 16):                         # visor, with the eye that scans
        for y in range(3, 6): px[rx + x, ry + y] = C(1, 0, 0)
    e = 12 if face > 0 else 9
    for x in range(e, e + 3): px[rx + x, ry + 4] = C(7, 1, 0)
    px[rx + e + 1, ry + 4] = C(7, 6, 4)
robot(15, 61, 1)
robot(219, 61, -1)

im.save(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), 'card.png'))
