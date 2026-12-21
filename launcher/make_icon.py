#!/usr/bin/env python3
"""Writes launcher/gaia.ico: an amber heart with a leaf vein on a dark forest disc, 16 to 256 px.
Run by hand when the design changes (the .ico is committed): python3 launcher/make_icon.py"""
import math, os, struct, zlib

AMBER, DARK, RIM = (255, 184, 89), (15, 26, 17), (135, 101, 52)

def heart(x, y):
    # Implicit heart curve, (x, y) in -1.3..1.3 with y up: negative inside.
    return (x * x + y * y - 1) ** 3 - x * x * y ** 3

def image(size):
    n = 4  # supersampling per axis, for smooth edges
    rows = []
    for py in range(size):
        row = []
        for px in range(size):
            acc = [0.0, 0.0, 0.0, 0.0]
            for sy in range(n):
                for sx in range(n):
                    u = (px + (sx + 0.5) / n) / size * 2 - 1
                    v = 1 - (py + (sy + 0.5) / n) / size * 2
                    d = math.hypot(u, v)
                    if d > 0.98:
                        continue
                    c = RIM if d > 0.9 else DARK
                    hx, hy = u * 1.55, (v + 0.05) * 1.55
                    if heart(hx, hy) < 0:
                        # Leaf veins: the midrib, and side veins rising out of it.
                        vein = abs(hx) < 0.06 and hy < 0.75 or any(
                            hy > c and abs(abs(hx) - (hy - c) * 0.9) < 0.05 for c in (-0.85, -0.35, 0.15))
                        c = tuple(int(k * 0.62) for k in AMBER) if vein and size >= 32 else AMBER
                    for i in range(3):
                        acc[i] += c[i]
                    acc[3] += 255
            k = n * n
            a = acc[3] / k
            row.append((0, 0, 0, 0) if a == 0 else tuple(int(acc[i] / (acc[3] / 255)) for i in range(3)) + (int(a),))
        rows.append(row)
    return rows

def png(img):
    w = len(img)
    raw = b''.join(b'\0' + bytes(v for p in row for v in p) for row in img)
    chunk = lambda t, d: struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
    return b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, w, 8, 6, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b'')

sizes = [16, 24, 32, 48, 64, 128, 256]
images = [png(image(s)) for s in sizes]
head = struct.pack('<HHH', 0, 1, len(sizes))
offset = 6 + 16 * len(sizes)
entries = b''
for s, data in zip(sizes, images):
    entries += struct.pack('<BBBBHHII', s % 256, s % 256, 0, 0, 1, 32, len(data), offset)
    offset += len(data)
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'gaia.ico')
open(path, 'wb').write(head + entries + b''.join(images))
