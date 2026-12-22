"""Arte isométrico original de NEXUS LAB, sin descargas ni servicios externos.

Conserva la ilustración 2.5D anterior y los retratos de las fichas. La oficina
orbital actual se construye en lib/features/office/game/three_d/ con mallas 3D.

Uso: python3 tools/generate_iso_art.py (requiere Pillow).
Se dibuja a 2x para suavizar bordes. Suelo, objetos y avatares se precalculan;
Python no se ejecuta en Flutter. La proyección conserva las coordenadas actuales.
"""
from __future__ import annotations

import json
import math
import random
from dataclasses import dataclass
from pathlib import Path

from PIL import Image, ImageColor, ImageDraw, ImageFilter, ImageFont

BASE = Path(__file__).resolve().parent.parent
OUT = BASE / "assets" / "images"
FONT = BASE / "tools" / "fonts" / "DejaVuSans.ttf"
WIDTH, HEIGHT = 3800, 2010
OX, OY, TX, TY = 1540, 155, 32, 16
SCALE = 2
RNG = random.Random(22)


def rgb(color):
    return ImageColor.getrgb(color) if isinstance(color, str) else color


def mix(a, b, amount):
    return tuple(round(x + (y - x) * amount) for x, y in zip(rgb(a), rgb(b)))


def point(x, y, z=0):
    return OX + (x - y) * TX, OY + (x + y) * TY - z


class Surface:
    """Lienzo local que acepta coordenadas del mundo completo."""

    def __init__(self, size, offset=(0, 0), background=(0, 0, 0, 0)):
        self.image = Image.new("RGBA", tuple(v * SCALE for v in size), background)
        self.draw = ImageDraw.Draw(self.image)
        self.offset = offset

    def xy(self, p):
        return tuple((p[i] - self.offset[i]) * SCALE for i in (0, 1))

    def box(self, bounds):
        return (*self.xy(bounds[:2]), *self.xy(bounds[2:]))

    def poly(self, points, color):
        self.draw.polygon([self.xy(p) for p in points], fill=color)

    def line(self, points, color, width=1):
        self.draw.line([self.xy(p) for p in points], fill=color,
                       width=max(1, round(width * SCALE)), joint="curve")

    def ellipse(self, bounds, color):
        self.draw.ellipse(self.box(bounds), fill=color)

    def rect(self, bounds, color, radius=0):
        self.draw.rounded_rectangle(self.box(bounds), radius=radius * SCALE, fill=color)

    def text(self, p, value, size, color, anchor="la"):
        self.draw.text(self.xy(p), value, fill=color,
                       font=ImageFont.truetype(str(FONT), round(size * SCALE)), anchor=anchor)

    def gradient(self, points, top, bottom):
        pts = [self.xy(p) for p in points]
        left, upper = math.floor(min(p[0] for p in pts)), math.floor(min(p[1] for p in pts))
        right, lower = math.ceil(max(p[0] for p in pts)) + 1, math.ceil(max(p[1] for p in pts)) + 1
        w, h = right - left, lower - upper
        mask = Image.new("L", (w, h))
        ImageDraw.Draw(mask).polygon([(x - left, y - upper) for x, y in pts], fill=255)
        strip = Image.new("RGBA", (1, h))
        strip.putdata([mix(top, bottom, i / max(h - 1, 1)) for i in range(h)])
        self.image.paste(strip.resize((w, h)), (left, upper), mask)

    def haze(self, bounds, color, blur=7, polygon=None):
        """Sombras suaves en recortes locales, sin filtrar el mapa completo."""
        pad = math.ceil(blur * 3)
        left, upper = math.floor(bounds[0] - pad), math.floor(bounds[1] - pad)
        right, lower = math.ceil(bounds[2] + pad), math.ceil(bounds[3] + pad)
        patch = Image.new("RGBA", ((right - left) * SCALE, (lower - upper) * SCALE))
        draw = ImageDraw.Draw(patch)
        if polygon:
            draw.polygon([((x - left) * SCALE, (y - upper) * SCALE) for x, y in polygon], fill=color)
        else:
            draw.ellipse(tuple((v - (left if i % 2 == 0 else upper)) * SCALE
                               for i, v in enumerate(bounds)), fill=color)
        patch = patch.filter(ImageFilter.GaussianBlur(blur * SCALE))
        self.image.alpha_composite(patch, tuple(round(v) for v in self.xy((left, upper))))

    def finish(self):
        return self.image.resize((self.image.width // SCALE, self.image.height // SCALE),
                                 Image.Resampling.LANCZOS)


def plane(s, x, y, w, h, color, z=0):
    s.poly([point(x, y, z), point(x + w, y, z), point(x + w, y + h, z), point(x, y + h, z)], color)


def block(s, x, y, w, h, height, color, z=0, top=None):
    a, b, c, e = [point(xx, yy, z + height)
                  for xx, yy in [(x, y), (x + w, y), (x + w, y + h), (x, y + h)]]
    bb, cc, ee = [point(xx, yy, z) for xx, yy in [(x + w, y), (x + w, y + h), (x, y + h)]]
    s.gradient([e, c, cc, ee], mix(color, "#ffffff", .04), mix(color, "#24343e", .23))
    s.gradient([b, c, cc, bb], mix(color, "#24343e", .17), mix(color, "#24343e", .36))
    s.gradient([a, b, c, e], top or mix(color, "#ffffff", .28), top or mix(color, "#ffffff", .15))
    s.line([e, a, b], mix(top or color, "#ffffff", .38), .7)


def shadow(s, x, y, w=1, h=.6, strength=65):
    points = [point(x - .15, y), point(x + w, y),
              point(x + w + .6, y + h + .5), point(x + .2, y + h + .5)]
    bounds = (min(p[0] for p in points), min(p[1] for p in points),
              max(p[0] for p in points), max(p[1] for p in points))
    s.haze(bounds, (26, 43, 46, strength), blur=7, polygon=points)


def cylinder(s, x, y, radius, height, color, z=0):
    sx, sy = point(x, y, z)
    r, ry = radius * 37, radius * 18.5
    s.gradient([(sx - r, sy - height), (sx + r, sy - height),
                (sx + r, sy), (sx - r, sy)], mix(color, "#ffffff", .2), mix(color, "#1c3039", .25))
    s.ellipse((sx - r, sy - ry, sx + r, sy + ry), mix(color, "#20333e", .22))
    s.ellipse((sx - r, sy - height - ry, sx + r, sy - height + ry), mix(color, "#ffffff", .22))


def rug(s, x, y, w, h, color):
    plane(s, x, y, w, h, mix(color, "#ffffff", .3), 1)
    plane(s, x + .10, y + .10, w - .20, h - .20, color, 1.2)
    for i in range(1, int(h * 5)):
        s.line([point(x + .16, y + i * .2, 1.3), point(x + w - .16, y + i * .2, 1.3)],
               mix(color, "#ffffff", .045), .45)


def plant(s, x, y, large=False):
    size = 1.35 if large else 1
    shadow(s, x - .4, y - .4, .8, .8, 55)
    cylinder(s, x, y, .32 * size, 21 * size, "#dbd8cb")
    sx, sy = point(x, y, 23 * size)
    s.ellipse((sx - 10 * size, sy - 4 * size, sx + 10 * size, sy + 4 * size), "#5a5549")
    for dx, height in [(-20, 42), (16, 46), (-8, 65), (6, 77), (22, 67), (-24, 63), (1, 47)]:
        ex, ey = sx + dx * size, sy - height * size
        s.line([(sx, sy), (ex, ey + 8 * size)], "#547f66", 1.6 * size)
        leaf = [(ex, ey + 15 * size), (ex - 11 * size, ey + 3 * size),
                (ex - 8 * size, ey - 9 * size), (ex + size, ey - 14 * size),
                (ex + 11 * size, ey - 5 * size), (ex + 10 * size, ey + 6 * size)]
        green = RNG.choice(["#46856c", "#659878", "#39755f", "#80ac82"])
        s.gradient(leaf, mix(green, "#c9dda5", .25), green)
        s.line([(ex, ey + 12 * size), (ex, ey - 8 * size)], mix(green, "#d3e6b9", .35), .7)


def chair(s, x, y, color="#46676a", facing="front"):
    shadow(s, x - .3, y - .3, .65, .7, 45)
    sx, sy = point(x, y)
    s.line([(sx, sy - 5), (sx, sy - 20)], "#697779", 4)
    for dx, dy in [(-17, -1), (-11, 7), (14, 7), (18, -3)]:
        s.line([(sx, sy - 4), (sx + dx, sy + dy)], "#67797c", 2.3)
        s.ellipse((sx + dx - 3, sy + dy - 2, sx + dx + 3, sy + dy + 2), "#37494e")
    block(s, x - .42, y - .42, .85, .85, 5, color, z=21)
    bx, by = sx + (9 if facing == "back" else -9), sy - 35
    s.rect((bx - 17, by - 23, bx + 15, by + 4), mix(color, "#192b33", .3), 9)
    s.rect((bx - 15, by - 22, bx + 13, by + 1), color, 8)
    s.line([(bx - 9, by - 18), (bx + 6, by - 18)], mix(color, "#ffffff", .17), 1)
    for dx in (-19, 17):
        s.line([(sx + dx, sy - 22), (sx + dx, sy - 32), (sx + dx + 9, sy - 28)], "#374e56", 2.5)


def screen(s, x, y, z=42, mode="code", width=1.05):
    def p(u, v):
        return point(x + u, y, z + v)
    s.line([p(width * .5, 3), p(width * .5, 16)], "#687b80", 3)
    plane(s, x + width * .28, y - .18, width * .5, .4, "#859597", z + 2)
    s.poly([p(-.04, 13), p(width + .04, 13), p(width + .04, 45), p(-.04, 45)], "#253942")
    s.poly([p(.04, 16), p(width - .04, 16), p(width - .04, 42), p(.04, 42)], "#12383f")
    if mode == "design":
        s.poly([p(.08, 19), p(width * .49, 19), p(width * .49, 39), p(.08, 39)], "#e9d7c2")
        s.poly([p(width * .57, 19), p(width - .09, 19), p(width - .09, 31), p(width * .57, 31)], "#b6caba")
        s.line([p(width * .59, 36), p(width - .1, 36)], "#d7a68e", 2)
    else:
        for row, length in enumerate([.68, .43, .59, .36, .64]):
            start = .13 + (row % 2) * .09
            s.line([p(start, 36 - row * 3.6), p(min(start + length, width - .1), 36 - row * 3.6)],
                   ["#91d4c3", "#e4c995", "#8eafca"][row % 3], 1.1)
    s.line([p(0, 45), p(width, 45)], "#708d92", .8)


def desk(s, x, y, dual=False, mode="code"):
    w, h, z = 3.3, 1.65, 39
    shadow(s, x, y, w, h, 65)
    for xx in (x + .15, x + w - .28):
        for yy in (y + .14, y + h - .24):
            block(s, xx, yy, .12, .12, z - 3, "#75878a")
    block(s, x + 2.44, y + .48, .65, .95, 30, "#d4dcd8")
    for zz in (12, 22):
        s.line([point(x + 2.47, y + 1.44, zz), point(x + 3.04, y + 1.44, zz)], "#aebcba", .8)
    block(s, x, y, w, h, 4, "#bc9876", z=z - 4, top="#dfc3a0")
    for i in (.48, 1.2):
        s.line([point(x + .05, y + i, z + .15), point(x + w - .05, y + i, z + .15)], "#d5b690", .5)
    plane(s, x + .65, y + .65, 1.65, .74, "#566e70", z + .3)
    screen(s, x + .55, y + .33, z, mode, 1.12)
    if dual:
        screen(s, x + 1.83, y + .33, z, mode, 1.05)
    plane(s, x + 1.1, y + .89, .85, .30, "#e4e9e3", z + 1)
    for i in range(4):
        s.line([point(x + 1.18 + i * .18, y + .94, z + 1.1),
                point(x + 1.18 + i * .18, y + 1.14, z + 1.1)], "#a3b5b3", .6)
    cylinder(s, x + 2.9, y + 1.12, .10, 7, "#f3eee2", z)
    block(s, x + .15, y + 1.03, .42, .45, 1.3, "#cf987e", z=z)


def shelf(s, x, y, color="#c8b190"):
    shadow(s, x, y, 3.3, .72)
    block(s, x, y, 3.5, .72, 66, color)
    for row in range(2):
        zz = 9 + row * 27
        s.poly([point(xx, y + .73, z) for xx, z in
                [(x + .13, zz), (x + 3.36, zz), (x + 3.36, zz + 21), (x + .13, zz + 21)]], "#7b8174")
        for i in range(9):
            xx = x + .24 + i * .31
            block(s, xx, y + .64, .18, .14, [13, 17, 15, 18][i % 4],
                  ["#e3ceaa", "#679488", "#b88269", "#9cabb8"][i % 4], z=zz)
    cylinder(s, x + .55, y + .3, .16, 15, "#e4e0cd", 66)
    sx, sy = point(x + .55, y + .3, 84)
    s.line([(sx, sy + 4), (sx - 5, sy - 11), (sx - 2, sy - 17)], "#7d9876", 2)


def sofa(s, x, y, color="#688b7e"):
    shadow(s, x, y, 3.6, 1.6, 70)
    for xx in (x + .2, x + 3.3):
        block(s, xx, y + 1.22, .13, .13, 9, "#7f7260")
    block(s, x, y, 3.6, 1.55, 16, color, z=9)
    block(s, x, y, 3.6, .30, 29, mix(color, "#203e3d", .16), z=24)
    for i in range(3):
        block(s, x + .28 + i * 1.03, y + .38, .98, .97, 8, mix(color, "#ffffff", .12), z=24)
    for xx in (x, x + 3.3):
        block(s, xx, y + .27, .30, 1.25, 19, mix(color, "#ffffff", .04), z=22)
    block(s, x + .48, y + .39, .58, .36, 18, "#dfc9a3", z=30)


def coffee_table(s, x, y):
    shadow(s, x, y, 1.8, 1.2)
    cylinder(s, x + .7, y + .6, .38, 21, "#a98e73")
    cylinder(s, x + .7, y + .6, .88, 4, "#e5c6a2", 21)
    block(s, x + .32, y + .45, .55, .4, 1.4, "#426b64", z=26)
    cylinder(s, x + .97, y + .75, .09, 6, "#f2ece0", 26)


def coffee_bar(s, x, y):
    shadow(s, x, y, 5.2, 1.2)
    block(s, x, y, 5.1, 1.2, 42, "#b99472")
    for i in range(1, 5):
        s.line([point(x + i, y + 1.21, 3), point(x + i, y + 1.21, 39)], "#9a795d", 1)
    block(s, x - .08, y - .06, 5.26, 1.34, 4, "#dfdcd0", z=42, top="#efeee5")
    block(s, x + .65, y + .18, 1.15, .66, 35, "#344a4b", z=46)
    block(s, x + .76, y + .80, .90, .07, 22, "#1d3035", z=54)
    sx, sy = point(x + 1.0, y + .88, 65)
    s.ellipse((sx - 3, sy - 3, sx + 3, sy + 3), "#85c6b2")
    cylinder(s, x + 1.30, y + 1, .11, 8, "#f0e6cd", 47)
    for i in range(3):
        cylinder(s, x + 3.1 + i * .4, y + .6, .12, 8, "#e6e5db", 46)


def round_table(s, x, y):
    shadow(s, x - .9, y - .9, 1.8, 1.8)
    cylinder(s, x, y, .25, 34, "#657b78")
    cylinder(s, x, y, 1.08, 4, "#d6ba94", 34)
    cylinder(s, x + .2, y + .2, .10, 6, "#edf1e5", 38)


def meeting_table(s, x, y):
    shadow(s, x, y, 6, 2.6, 65)
    block(s, x + .7, y + .7, .5, 1.1, 35, "#66837d")
    block(s, x + 4.7, y + .7, .5, 1.1, 35, "#66837d")
    block(s, x, y, 6.1, 2.7, 5, "#c3a27e", z=34, top="#e2c8a5")
    plane(s, x + 2.5, y + 1.1, 1.3, .45, "#657f79", 39.2)
    for xx in (x + .6, x + 3.8):
        plane(s, xx, y + 1.7, .8, .45, "#ecece1", 40)
        screen(s, xx, y + 1.6, 40, "code", .8)
    cylinder(s, x + 3, y + .7, .12, 10, "#c3dfd4", 39)


def wall_display(s, x, y, mode="dashboard"):
    block(s, x, y, 3.65, .09, 57, "#213d44", z=27)
    def p(u, z):
        return point(x + u, y + .105, z)
    s.poly([p(.12, 31), p(3.53, 31), p(3.53, 80), p(.12, 80)], "#19434a")
    if mode == "board":
        s.poly([p(.13, 32), p(3.52, 32), p(3.52, 79), p(.13, 79)], "#ececdf")
        for i in range(9):
            u, z = .35 + (i % 3) * 1.04, 40 + (i // 3) * 13
            s.poly([p(u, z), p(u + .62, z), p(u + .62, z + 8), p(u, z + 8)],
                   ["#c4d4b1", "#e4b79c", "#bccece"][i % 3])
    else:
        for i, bar in enumerate([14, 24, 18, 33, 28, 39]):
            u = .3 + i * .48
            s.poly([p(u, 35), p(u + .27, 35), p(u + .27, 35 + bar), p(u, 35 + bar)],
                   "#79b9a5" if i < 5 else "#dfc89c")
        s.line([p(.22, 77), p(2.4, 77)], "#b5d8c9", 1.2)


def server(s, x, y):
    shadow(s, x, y, 1.15, .9)
    block(s, x, y, 1.15, .9, 78, "#334b50")
    for i in range(6):
        z = 9 + i * 10
        s.line([point(x + .12, y + .91, z), point(x + .98, y + .91, z)], "#192f38", 4)
        sx, sy = point(x + .22, y + .92, z + 1)
        s.ellipse((sx - 1.4, sy - 1.4, sx + 1.4, sy + 1.4), "#93d9ab")


def floor_lamp(s, x, y):
    shadow(s, x - .3, y - .3, .6, .6)
    cylinder(s, x, y, .32, 4, "#b8aa8c")
    sx, sy = point(x, y)
    s.line([(sx, sy - 4), (sx, sy - 103)], "#b4a382", 3)
    s.haze((sx - 15, sy - 109, sx + 15, sy - 82), (255, 222, 153, 50), 10)
    s.gradient([(sx - 10, sy - 112), (sx + 10, sy - 112),
                (sx + 17, sy - 87), (sx - 17, sy - 87)], "#f5e6c6", "#ddcca5")
    s.ellipse((sx - 17, sy - 91, sx + 17, sy - 83), "#ffefcb")


@dataclass(frozen=True)
class Room:
    x: int
    y: int
    x2: int
    y2: int
    name: str
    subtitle: str
    kind: str
    accent: str


ROOMS = [
    Room(3, 3, 15, 13, "DIRECCIÓN", "01  /  ESTRATEGIA", "wood", "#d8b888"),
    Room(18, 3, 30, 13, "REUNIONES", "02  /  COLABORACIÓN", "wood", "#d8b888"),
    Room(33, 3, 45, 13, "INVESTIGACIÓN", "03  /  EXPLORAR", "sage", "#8bb9a2"),
    Room(3, 17, 15, 27, "DISEÑO", "04  /  CREAR", "clay", "#d5a28d"),
    Room(18, 17, 30, 27, "REDACCIÓN", "05  /  CONTAR HISTORIAS", "sage", "#9abbac"),
    Room(33, 17, 45, 27, "DESARROLLO", "06  /  CONSTRUIR", "blue", "#8fbdc6"),
    Room(3, 31, 15, 41, "QA / PRUEBAS", "07  /  CUIDAR EL DETALLE", "blue", "#a3b5cd"),
    Room(18, 31, 30, 41, "OPERACIONES", "08  /  CONECTAR", "sage", "#8fbaa6"),
    Room(33, 31, 45, 41, "CAFETERÍA", "09  /  TOMAR UN RESPIRO", "wood", "#d8bb93"),
    Room(48, 5, 59, 18, "LOUNGE", "10  /  COMPARTIR IDEAS", "wood", "#a8b894"),
    Room(48, 24, 61, 42, "CLUB", "11  /  DESCONECTAR", "club", "#b0a7cc"),
]


def rear_wall(s, room, side):
    x, y, x2, y2, height = room.x, room.y, room.x2, room.y2, 108
    if side == "left":
        block(s, x - .14, y, .14, y2 - y, height, "#a4b9b2", top="#eef0e5")
        for yy in [y + .25 + i * .27 for i in range(10)]:
            block(s, x + .015, yy, .04, .09, height - 9, "#bfa783", z=5)
        s.line([point(x + .04, y + 3.3, 8), point(x + .04, y2, 8)], "#78938b", 2)
        s.line([point(x + .04, y + 3.3, 101), point(x + .04, y2, 101)], "#faf0cf", 2.4)
    else:
        block(s, x, y - .14, x2 - x, .14, height, "#dbe0d5", top="#f6f3e9")
        for i in range(3):
            xx = x + 3.1 + i * 2.65
            if xx + 2.4 > x2 - .2:
                continue
            a, b, c, e = [point(px, y + .025, z) for px, z in
                          [(xx, 17), (xx + 2.4, 17), (xx + 2.4, 98), (xx, 98)]]
            s.gradient([a, b, c, e], "#dceeed", "#8eafb5")
            s.poly([point(xx + .1, y + .027, 22), point(xx + .7, y + .027, 22),
                    point(xx + 2.2, y + .027, 94), point(xx + 1.6, y + .027, 94)], "#c4dcdb")
            s.line([a, e, c, b, a], "#779494", 2)
            s.line([point(xx + 1.2, y + .03, 17), point(xx + 1.2, y + .03, 98)], "#edf1e5", 2)
        s.line([point(x + .1, y + .03, 7), point(x2, y + .03, 7)], "#a7b8ae", 2.5)


def glass_partition(s, x, y, w):
    points = [point(x, y, 3), point(x + w, y, 3), point(x + w, y, 30), point(x, y, 30)]
    layer = Image.new("RGBA", s.image.size)
    ImageDraw.Draw(layer).polygon([s.xy(p) for p in points], fill=(189, 224, 218, 65))
    s.image.alpha_composite(layer)
    s.line([point(x, y, 30), point(x + w, y, 30)], "#d1e6df", 1.4)
    for xx in (x, x + w):
        s.line([point(xx, y, 0), point(xx, y, 32)], "#78968f", 2)
    s.line([point(x + .2, y, 8), point(x + w - .2, y, 22)], "#eff7ea", .8)


def room_sign(s, room):
    sx, sy = point(room.x + 3.1, room.y + .65, 119)
    font = ImageFont.truetype(str(FONT), 19 * SCALE)
    width = max(174, math.ceil(font.getlength(room.name) / SCALE) + 32)
    s.haze((sx - width / 2, sy + 38, sx + width / 2, sy + 52), (16, 34, 42, 50), 5)
    s.rect((sx - width / 2, sy, sx + width / 2, sy + 49), "#203b43", 8)
    s.rect((sx - width / 2 + 1, sy + 1, sx + width / 2 - 1, sy + 48), "#29474c", 7)
    s.rect((sx - width / 2 + 10, sy + 10, sx - width / 2 + 13, sy + 39), room.accent, 1)
    s.text((sx - width / 2 + 23, sy + 7), room.subtitle, 8, "#b9ccc4")
    s.text((sx - width / 2 + 23, sy + 20), room.name, 18, "#f4f1e5")


@dataclass
class ObjectArt:
    image: Image.Image
    position: tuple[int, int]
    depth: int
    name: str


def make_object(fn, x, y, *args, depth=None, name=None, **kwargs):
    sx, sy = point(x, y)
    offset = (math.floor(sx - 550), math.floor(sy - 380))
    surface = Surface((1100, 800), offset)
    fn(surface, x, y, *args, **kwargs)
    bounds = surface.image.getbbox()
    if bounds is None:
        raise ValueError(f"Objeto vacío: {fn.__name__}")
    left, top = (math.floor(v / SCALE) for v in bounds[:2])
    right, bottom = (math.ceil(v / SCALE) for v in bounds[2:])
    art = surface.image.crop((left * SCALE, top * SCALE, right * SCALE, bottom * SCALE))
    art = art.resize((right - left, bottom - top), Image.Resampling.LANCZOS)
    # El centro de la huella, no la esquina trasera, decide la profundidad.
    footprint = {desk: 2.475, shelf: 2.11, sofa: 2.575, coffee_table: 1.3,
                 coffee_bar: 3.15, meeting_table: 4.4, wall_display: 1.82, server: 1.025}
    center = args[0] / 2 if fn is glass_partition else footprint.get(fn, 0)
    return ObjectArt(art, (offset[0] + left, offset[1] + top),
                     round(sy + center * TY if depth is None else depth), name or fn.__name__)


def floor_scene():
    s = Surface((WIDTH, HEIGHT), background="#152732")
    s.gradient([(0, 0), (WIDTH, 0), (WIDTH, HEIGHT), (0, HEIGHT)], "#12242e", "#263d46")
    corners = [point(0, 0), point(62, 0), point(62, 44), point(0, 44)]
    bounds = (min(x for x, y in corners) - 30, min(y for x, y in corners) + 40,
              max(x for x, y in corners) + 40, max(y for x, y in corners) + 65)
    s.haze(bounds, (3, 12, 19, 110), 25, [(x + 15, y + 48) for x, y in corners])
    block(s, 0, 0, 62, 44, 29, "#758e8d", z=-29, top="#d8dbd0")
    for a, b in [(point(0, 44, -19), point(62, 44, -19)),
                 (point(62, 0, -19), point(62, 44, -19))]:
        s.line([a, b], "#b3c0b4", 2)
    for yy in range(0, 44, 2):
        for xx in range(0, 62, 2):
            plane(s, xx + .018, yy + .018, 1.964, 1.964,
                  ["#d6dacf", "#d4d9d0", "#d9ddd3"][(xx // 2 + yy // 2) % 3])
    for room in ROOMS:
        x, y, w, h = room.x, room.y, room.x2 - room.x, room.y2 - room.y
        if room.kind == "wood":
            for row in range(h * 2):
                yy = y + row * .5
                for col in range(math.ceil(w / 3)):
                    xx = x + col * 3
                    plane(s, xx + .012, yy + .012, min(2.976, room.x2 - xx - .012), .476,
                          ["#d6c3a7", "#ddc9ab", "#dac5a6", "#d2bea0"][(row * 3 + col) % 4], .2)
                    s.line([point(xx + .2, yy + .25, .3),
                            point(min(xx + 2.7, room.x2 - .1), yy + .25, .3)], "#cdb99c", .35)
        else:
            palette = {"sage": ["#bdc9b9", "#bac6b6", "#b7c4b6"],
                       "blue": ["#b6c9ca", "#b9cccd", "#b3c5c7"],
                       "clay": ["#d4c1b1", "#d7c4b5", "#d1beaf"],
                       "club": ["#657280", "#697681", "#63717d"]}[room.kind]
            plane(s, x, y, w, h, palette[0], .2)
            for yy in range(y, room.y2):
                for xx in range(x, room.x2):
                    plane(s, xx + .012, yy + .012, .976, .976, palette[(xx + yy * 2) % 3], .3)
        if room.kind != "club":
            for xx in (x + 4.2, x + 7.2):
                beam = [point(xx, y + .2), point(xx + 1.8, y + .2),
                        point(xx + 3.4, y + 3.2), point(xx + 1.5, y + 3.2)]
                bounds = (min(p[0] for p in beam), min(p[1] for p in beam),
                          max(p[0] for p in beam), max(p[1] for p in beam))
                s.haze(bounds, (255, 244, 209, 45), 8, beam)
        if room.name not in ("CAFETERÍA", "CLUB"):
            color = {"wood": "#a4b2a0", "sage": "#92aca0", "blue": "#8ca9ae", "clay": "#b59c89"}[room.kind]
            rug(s, x + 2, y + 3.2, w - 3.5, h - 4.1, color)
    for x in (16.2, 31.2, 46.2):
        s.line([point(x, 2), point(x, 42)], "#bec8ba", 1.3)
        s.line([point(x + .22, 2), point(x + .22, 42)], "#e7e8d9", 1)
    for y in (15, 29):
        for x in (16.8, 31.8, 46.8):
            for dx in (-.28, 0, .28):
                plane(s, x + dx, y, .10, .5, "#809d91", .5)
    return s.finish()


def populate():
    objects = []
    def add(fn, x, y, *args, **kwargs):
        objects.append(make_object(fn, x, y, *args, **kwargs))

    for room in ROOMS:
        x, y, x2, y2 = room.x, room.y, room.x2, room.y2
        for side in ("left", "back"):
            add(lambda s, xx, yy, r=room, side=side: rear_wall(s, r, side),
                x, y, name=f"wall_{room.name}_{side}")
        add(lambda s, xx, yy, r=room: room_sign(s, r), x + 3.1, y + .65,
            depth=point(x2, y2)[1] + 2, name=f"sign_{room.name}")
        add(plant, x + 1.4, y + 2.0, large=True)
        add(plant, x2 - 1.2, y2 - 1.15)
        add(glass_partition, x + .4, y2, 3.6)
        add(glass_partition, x + 7.7, y2, max(1.8, x2 - x - 8.1))
        if room.name == "DIRECCIÓN":
            add(shelf, x + 5.2, y + 1.0)
            add(desk, x + 5.5, y + 4.8, True)
            add(chair, x + 6.9, y + 7.1, "#526e66")
            add(sofa, x + 1.7, y + 5.5, "#607f72")
            add(coffee_table, x + 2.8, y + 7.7)
            add(floor_lamp, x + 1.5, y + 8.6)
        elif room.name == "REUNIONES":
            add(wall_display, x + 5, y + .25)
            for cx in (x + 3.3, x + 5.6, x + 7.9):
                add(chair, cx, y + 3.7, "#78918b", "back")
            add(meeting_table, x + 2.7, y + 4.3)
            for cx in (x + 3.3, x + 5.6, x + 7.9):
                add(chair, cx, y + 7.8, "#55776e")
        elif room.name in ("INVESTIGACIÓN", "DISEÑO", "REDACCIÓN", "DESARROLLO", "QA / PRUEBAS", "OPERACIONES"):
            mode = "design" if room.name in ("DISEÑO", "REDACCIÓN") else "code"
            add(wall_display, x + 4.3, y + .22,
                "board" if mode == "design" or room.name == "QA / PRUEBAS" else "dashboard")
            add(desk, x + 2.4, y + 3.9, True, mode)
            add(chair, x + 3.9, y + 6.2, "#647f77")
            add(desk, x + 7.0, y + 5.4, True, mode)
            add(chair, x + 8.6, y + 7.7, "#657e81")
            add(shelf, x + 7.1, y + 1.6)
            if room.name == "OPERACIONES":
                add(server, x + 1.05, y + 5.6)
                add(server, x + 1.05, y + 7.0)
        elif room.name == "CAFETERÍA":
            add(coffee_bar, x + 3.1, y + 1.8)
            for cx, cy in [(x + 3.6, y + 6.9), (x + 8, y + 6.8)]:
                add(chair, cx - .9, cy - 1.0, "#8b9a79", "back")
                add(round_table, cx, cy)
                add(chair, cx + .6, cy + 1.2, "#8b9a79")
        elif room.name == "LOUNGE":
            add(shelf, x + 5.6, y + 1.4)
            add(sofa, x + 2.1, y + 4.3, "#809075")
            add(sofa, x + 5.6, y + 8.3, "#809d99")
            add(coffee_table, x + 4.5, y + 7.0)
            add(floor_lamp, x + 1.6, y + 8)
            add(plant, x + 2.2, y + 11, True)
        else:
            add(sofa, x + 2.4, y + 4.0, "#9b92ab")
            add(coffee_table, x + 3.7, y + 6.7)
            add(sofa, x + 7.5, y + 11.5, "#728f94")
            add(coffee_bar, x + 5, y + 1.8)
            add(floor_lamp, x + 1.8, y + 7.4)
            add(floor_lamp, x + 11.5, y + 11.8)
            add(round_table, x + 4.2, y + 13.5)
            add(chair, x + 4.8, y + 15, "#a399ad")
            add(plant, x + 1.3, y + 14.7, True)
            add(wall_display, x + 4.2, y + .2)
    for x, y in [(16.8, 14.7), (31.8, 14.7), (46.8, 14.7), (16.8, 29),
                 (31.8, 29), (46.8, 29), (46.8, 40.5), (59, 20.5)]:
        add(plant, x, y, True)
    return sorted(objects, key=lambda obj: obj.depth)


AGENTS = [
    ("atlas", "ATLAS", "INVESTIGANDO", "#62ab91", "#b98260", "#273c3c", "glasses"),
    ("nova", "NOVA", "DISEÑANDO", "#b19bbf", "#efc39d", "#563d49", "bob"),
    ("byte", "BYTE", "PROGRAMANDO", "#779db7", "#c7936c", "#30343e", "headphones"),
    ("echo", "ECHO", "PROBANDO", "#d3b576", "#d7ac85", "#53443f", "glasses"),
    ("vision", "VISION", "REDACTANDO", "#c98e88", "#dbac85", "#805d4b", "bob"),
    ("ops", "OPS", "MONITOREANDO", "#8fb6a9", "#a97c58", "#253d3e", "beard"),
    ("luna", "LUNA", "DÍA LIBRE", "#b8a4c3", "#e8b895", "#765065", "bob"),
]


def avatar(agent):
    name, display, state, shirt, skin, hair, style = agent
    s = Surface((104, 120))
    s.haze((29, 104, 83, 117), (13, 30, 37, 80), 3)
    s.ellipse((26, 103, 83, 116), (142, 197, 174, 58))
    s.ellipse((31, 105, 78, 113), (23, 49, 49, 22))
    for dx, dy in [(0, 0), (22, -2)]:
        s.rect((36 + dx, 77 + dy, 48 + dx, 105 + dy), "#344b58", 5)
        s.rect((36 + dx, 79 + dy, 40 + dx, 101 + dy), "#48616a", 2)
        s.rect((31 + dx, 100 + dy, 49 + dx, 109 + dy), "#d5dcd4", 4)
        s.line([(33 + dx, 108 + dy), (47 + dx, 108 + dy)], "#77918d", 1.5)
    if style == "bob":
        s.rect((31, 21, 76, 64), hair, 15)
    s.gradient([(35, 56), (67, 53), (77, 85), (64, 91), (33, 87), (29, 66)],
               mix(shirt, "#ffffff", .19), mix(shirt, "#263e46", .20))
    s.line([(68, 62), (74, 81), (64, 86)], mix(shirt, "#223a42", .23), 3)
    s.rect((46, 47, 60, 61), mix(skin, "#643c32", .15), 5)
    s.poly([(41, 56), (48, 56), (53, 65), (57, 55), (63, 55), (59, 66), (49, 67)], "#e4e8de")
    s.line([(48, 61), (46, 76), (52, 81), (56, 75), (55, 62)], "#789895", 1)
    s.rect((47, 73, 57, 82), "#f1f0e4", 2)
    s.rect((49, 75, 53, 78), shirt, 1)
    s.line([(34, 61), (29, 77), (37, 85)], mix(shirt, "#ffffff", .08), 11)
    s.ellipse((31, 78, 42, 89), skin)
    s.line([(70, 62), (77, 75), (70, 81)], mix(shirt, "#263c47", .12), 10)
    s.rect((59, 72, 76, 86), "#38545b", 3)
    s.line([(62, 76), (72, 75)], "#acd2c2", 1)
    s.ellipse((67, 79, 76, 87), mix(skin, "#ffffff", .07))
    s.ellipse((29, 33, 39, 46), mix(skin, "#754d3c", .15))
    s.ellipse((69, 32, 78, 44), mix(skin, "#754d3c", .19))
    for inset in range(14):
        s.ellipse((34 + inset * .28, 21 + inset * .15, 74 - inset * .60, 57 - inset * .38),
                  mix(mix(skin, "#84563f", .24), mix(skin, "#fff2d4", .20), inset / 13))
    s.rect((32, 16, 73, 34), hair, 12)
    s.ellipse((34, 15, 65, 33), mix(hair, "#ffffff", .09))
    s.poly([(36, 29), (49, 26), (63, 32), (72, 30), (71, 22), (41, 20)], hair)
    s.rect((33, 27, 39, 39), hair, 3)
    s.rect((69, 26, 74, 36), hair, 3)
    for xx in (46, 63):
        s.ellipse((xx - 1.8, 38, xx + 1.8, 42), "#273e42")
        s.ellipse((xx - .6, 38.2, xx + .4, 39.2), "#f4f0dc")
    s.ellipse((54, 42, 61, 46), mix(skin, "#a36a51", .25))
    s.line([(51, 50), (55, 51), (59, 49.8)], "#a56e60", 1.2)
    if style == "glasses":
        for xx in (40, 58):
            s.line([(xx, 36), (xx + 12, 36), (xx + 12, 43), (xx, 43), (xx, 36)], "#38565b", 1.4)
        s.line([(52, 38), (58, 38)], "#38565b", 1.2)
    elif style == "headphones":
        s.line([(31, 32), (32, 21), (42, 14), (62, 14), (74, 23), (76, 34)], "#506772", 4)
        s.rect((27, 29, 35, 43), "#213f4b", 4)
        s.rect((72, 28, 80, 42), "#213f4b", 4)
        s.line([(78, 40), (74, 47), (65, 48)], "#455e65", 1.5)
    elif style == "beard":
        s.line([(40, 47), (44, 53), (56, 57), (67, 52), (70, 46)], hair, 3)
    s.finish().save(OUT / f"agent_{name}.png", optimize=True)
    label = Surface((184, 164))
    label.haze((25, 5, 160, 39), (9, 24, 32, 65), 4)
    label.rect((20, 2, 164, 40), "#213e47", 8)
    label.rect((21, 3, 163, 39), "#2c4b51", 7)
    label.ellipse((31, 12, 37, 18), "#9bd7b8" if name != "luna" else "#cbb7df")
    label.text((44, 6), display, 13, "#f3f1e5")
    label.text((31, 24), state, 8, "#b9d3c8")
    label.poly([(87, 40), (97, 40), (92, 45)], "#2c4b51")
    label.image.alpha_composite(s.image, (40 * SCALE, 49 * SCALE))
    label.finish().save(OUT / f"agent_{name}_label.png", optimize=True)


def save_atlas(objects):
    atlas_width, padding = 2048, 3
    rows, x, y, row_height = [], padding, padding, 0
    for obj in objects:
        w, h = obj.image.size
        if x + w + padding > atlas_width:
            x, y, row_height = padding, y + row_height + padding, 0
        rows.append((obj, x, y))
        x += w + padding
        row_height = max(row_height, h)
    atlas = Image.new("RGBA", (atlas_width, y + row_height + padding))
    manifest = {"world": [WIDTH, HEIGHT], "projection": [OX, OY, TX, TY],
                "agentSize": [184, 164], "objects": []}
    for obj, x, y in rows:
        atlas.alpha_composite(obj.image, (x, y))
        manifest["objects"].append({"name": obj.name, "source": [x, y, *obj.image.size],
                                    "position": list(obj.position), "depth": obj.depth})
    atlas.save(OUT / "office_objects.png", optimize=True)
    (OUT / "office_scene.json").write_text(
        json.dumps(manifest, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")


def main():
    RNG.seed(22)
    OUT.mkdir(parents=True, exist_ok=True)
    floor = floor_scene()
    floor.convert("RGB").save(OUT / "office_floor.png", optimize=True)
    objects = populate()
    save_atlas(objects)
    preview = floor.copy()
    for obj in objects:
        preview.alpha_composite(obj.image, obj.position)
    preview.convert("RGB").save(OUT / "nexus_world.png", optimize=True)
    for agent in AGENTS:
        avatar(agent)
    print(f"Oficina {WIDTH}×{HEIGHT}: {len(objects)} objetos con profundidad y {len(AGENTS)} agentes.")


if __name__ == "__main__":
    main()
