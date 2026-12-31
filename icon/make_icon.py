#!/usr/bin/env python3
"""The icon of the program: a piece of anthracite, computed and not drawn.

The stone is what seventeen half spaces n.x <= d have in common. Their normals are spread by the golden angle, as the seeds
of a sunflower are, so each cut leaves one flat facet; the tone of a facet follows from the angle of its normal to the light.

usage: make_icon.py <path of rsvg-convert>   writes the files beside this one and those of android/res
"""
import math
import struct
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
RES = HERE.parent / "android" / "res"
GOLDEN_ANGLE = 2 * math.pi / ((1 + 5**0.5) / 2) ** 2
CUTS = 17
SHAPE = (0.86, 1.08, 0.86)
TURN = tuple(math.radians(a) for a in (-20, 16, 7))
ICO_SIZES = (16, 20, 24, 32, 40, 48, 64, 128, 256)
BACKGROUND = "#0c0e13"


def dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def unit(a):
    size = math.sqrt(dot(a, a))
    return tuple(x / size for x in a)


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def turned(p):
    x, y, z = p
    a, b, c = TURN
    y, z = y * math.cos(a) - z * math.sin(a), y * math.sin(a) + z * math.cos(a)
    x, z = x * math.cos(b) + z * math.sin(b), -x * math.sin(b) + z * math.cos(b)
    return (x * math.cos(c) - y * math.sin(c), x * math.sin(c) + y * math.cos(c), z)


def cuts():
    """The half spaces: tangent to an ellipsoid, some of them cut a little deeper."""
    planes = []
    for i in range(CUTS):
        z = 1 - (2 * i + 1) / CUTS
        r = math.sqrt(1 - z * z)
        a = 1.1 + i * GOLDEN_ANGLE
        n = unit((r * math.cos(a) / SHAPE[0], r * math.sin(a) / SHAPE[1], z / SHAPE[2]))
        depth = math.sqrt(sum((x * s) ** 2 for x, s in zip(n, SHAPE)))
        planes.append((n, depth * (1 - 0.09 * math.sin(5 * i))))
    return planes


def cut_off(polygon, n, d):
    """The part of a polygon inside n.x <= d."""
    kept = []
    for a, b in zip(polygon, polygon[1:] + polygon[:1]):
        s, t = dot(n, a) - d, dot(n, b) - d
        if s <= 1e-9:
            kept.append(a)
        if (s < -1e-9 and t > 1e-9) or (s > 1e-9 and t < -1e-9):
            kept.append(tuple(x + (y - x) * s / (s - t) for x, y in zip(a, b)))
    return kept


def facets():
    """(normal, corners) of every facet that is seen, turned to its place."""
    planes = cuts()
    seen = []
    for i, (n, d) in enumerate(planes):
        u = unit(cross(n, (0, 0, 1) if abs(n[2]) < 0.9 else (1, 0, 0)))
        v = cross(n, u)
        polygon = [
            tuple(n[k] * d + 9 * (a * u[k] + b * v[k]) for k in range(3)) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))
        ]
        for j, (m, e) in enumerate(planes):
            if i != j and polygon:
                polygon = cut_off(polygon, m, e)
        if len(polygon) >= 3 and turned(n)[2] > 1e-6:
            seen.append((turned(n), [turned(p) for p in polygon]))
    return seen


KEY = unit((-0.55, 0.72, 0.62))
RIM = unit((0.85, -0.25, 0.35))
FILL = unit((-0.75, -0.45, 0.5))
TONES = (
    (0, (17, 19, 25)), (0.22, (36, 40, 51)), (0.45, (74, 82, 101)), (0.68, (134, 146, 172)), (0.86, (196, 207, 228)),
    (1, (246, 249, 255)),
)


def tone(n):
    half = unit((KEY[0], KEY[1], KEY[2] + 1))
    return (
        0.06 + 0.50 * max(0, dot(n, KEY)) ** 1.6 + 0.48 * max(0, dot(n, half)) ** 14
        + 0.34 * max(0, dot(n, RIM)) ** 2.5 + 0.14 * max(0, dot(n, FILL)) ** 2
    )


def colour(t):
    t = max(0, min(1, t))
    for (a, c), (b, e) in zip(TONES, TONES[1:]):
        if t <= b:
            return "#%02x%02x%02x" % tuple(round(x + (y - x) * (t - a) / (b - a)) for x, y in zip(c, e))
    raise ValueError(t)


def picture(size, span):
    """Facets as (corners, tone, ends of the light over it) and edges as (from, to, colour), in a square of that size."""
    stone = facets()
    xs = [p[0] for _, q in stone for p in q]
    ys = [p[1] for _, q in stone for p in q]
    k = span / max(max(xs) - min(xs), max(ys) - min(ys))
    mx, my = (max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2
    faces, edges = [], {}
    for n, q in stone:
        corners = [(size / 2 + (x - mx) * k, size / 2 - (y - my) * k) for x, y, _ in q]
        lit = sorted(corners, key=lambda p: p[0] * 0.6 + p[1] * 0.8)
        faces.append((corners, tone(n), lit[0], lit[-1]))
        for a, b in zip(corners, corners[1:] + corners[:1]):
            key = tuple(sorted((round(x * 512 / size), round(y * 512 / size)) for x, y in (a, b)))
            edges.setdefault(key, (a, b, []))[2].append(tone(n))
    # an edge between two facets that are seen catches the light
    return faces, [(a, b, colour(max(t) + 0.16)) for a, b, t in edges.values() if len(t) == 2]


def path(points):
    return "M" + " ".join(f"{x:.2f} {y:.2f}" for x, y in points)


def svg():
    faces, edges = picture(512, 480)
    defs, body = [], []
    for i, (corners, t, a, b) in enumerate(faces):
        defs.append(
            f'<linearGradient id="f{i}" gradientUnits="userSpaceOnUse" x1="{a[0]:.2f}" y1="{a[1]:.2f}" x2="{b[0]:.2f}" '
            f'y2="{b[1]:.2f}"><stop offset="0" stop-color="{colour(t + 0.075)}"/>'
            f'<stop offset="1" stop-color="{colour(t - 0.055)}"/></linearGradient>'
        )
        body.append(f'<path d="{path(corners)}Z" fill="url(#f{i})" stroke="{colour(t)}" stroke-width=".8" stroke-linejoin="round"/>')
    for a, b, c in edges:
        body.append(f'<path d="{path((a, b))}" stroke="{c}" stroke-width="2.4" stroke-linecap="round" opacity=".8"/>')
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">\n<defs>\n' + "\n".join(defs) + "\n</defs>\n"
        + "\n".join(body) + "\n</svg>\n"
    )


def android_vector():
    """The stone in the layer of 108 dp whose middle 66 dp every launcher shows."""
    faces, edges = picture(108, 58)
    out = [
        '<?xml version="1.0" encoding="utf-8"?>', "<!-- Written by icon/make_icon.py. -->",
        '<vector xmlns:android="http://schemas.android.com/apk/res/android" xmlns:aapt="http://schemas.android.com/aapt"',
        '    android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">',
    ]
    for corners, t, a, b in faces:
        out += [
            f'    <path android:pathData="{path(corners)}Z" android:strokeColor="{colour(t)}" android:strokeWidth="0.1">',
            '        <aapt:attr name="android:fillColor">',
            f'            <gradient android:type="linear" android:startX="{a[0]:.2f}" android:startY="{a[1]:.2f}"',
            f'                android:endX="{b[0]:.2f}" android:endY="{b[1]:.2f}" android:startColor="{colour(t + 0.075)}"',
            f'                android:endColor="{colour(t - 0.055)}" />', "        </aapt:attr>", "    </path>",
        ]
    for a, b, c in edges:
        out.append(
            f'    <path android:pathData="{path((a, b))}" android:strokeColor="{c}" android:strokeWidth="0.3" '
            'android:strokeLineCap="round" android:strokeAlpha="0.8" />'
        )
    return "\n".join(out + ["</vector>", ""])


def ico(pictures):
    """An .ico of PNG pictures, which Windows reads since Vista."""
    head = struct.pack("<HHH", 0, 1, len(pictures))
    at = len(head) + 16 * len(pictures)
    table, data = b"", b""
    for size, png in pictures:
        side = size % 256  # 256 is written as 0
        table += struct.pack("<BBBBHHII", side, side, 0, 0, 1, 32, len(png), at + len(data))
        data += png
    return head + table + data


def main():
    convert = sys.argv[1]
    source = HERE / "anthracite.svg"
    source.write_text(svg())

    def png(size):
        return subprocess.run([convert, "-w", str(size), "-h", str(size), source], check=True, capture_output=True).stdout

    (HERE / "anthracite.ico").write_bytes(ico([(size, png(size)) for size in ICO_SIZES]))
    (HERE / "anthracite.png").write_bytes(png(256))
    (RES / "drawable" / "stone.xml").write_text(android_vector())
    (RES / "values" / "icon.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n<!-- Written by icon/make_icon.py. -->\n<resources>\n'
        f'    <color name="icon_ground">{BACKGROUND}</color>\n</resources>\n'
    )


main()
