#!/usr/bin/env python3
"""Pliki próbne do podglądu rysunków DXF i DWG (pomiary, próby na żywo, ręczne oglądanie).

Wszystko jest wymyślone i liczone tutaj; nie pobieramy cudzych rysunków. Pliki DWG mają
tylko nagłówek z miniaturą (podgląd czyta wyłącznie ją), reszta to zera.

    python3 tool/gen_drawing_samples.py KATALOG

Powstają:
  duzy_200k.dxf       200 000 odcinków (siatka łamanych) i 2000 okręgów, $INSUNITS mm
  duzy_200k_bin.dxf   to samo binarnie
  geodezja.dxf        działki w układzie 2000 (współrzędne rzędu 5,5 i 7,5 mln m)
  zagniezdzone.dxf    blok w bloku 12 poziomów po 4 wstawienia (16,7 mln, limit)
  sam_siebie.dxf      blok wstawiający sam siebie i para bloków wstawiających się nawzajem
  splajn_1m.dxf       splajn z milionem punktów kontrolnych
  liczby_nan.dxf      współrzędne nan, inf, 1e300
  urwany.dxf          poprawny plik ucięty w połowie
  losowy.dxf          losowe bajty po nagłówku DXF
  r12_cp1250.dxf      R12 z polskimi literami w ANSI_1250
  rysunek_bmp.dwg     AC1032 z miniaturą BMP
  rysunek_png.dwg     AC1032 z miniaturą PNG (i BMP)
  rysunek_wmf.dwg     AC1018 z samą miniaturą WMF
  rysunek_bez.dwg     AC1027 bez miniatury
"""

import math
import os
import random
import struct
import sys
import zlib


class Dxf:
    """Grupy (kod, wartość); zapis tekstowy albo binarny."""

    def __init__(self, version="AC1015", codepage="ANSI_1252", units=None):
        self.version = version
        self.codepage = codepage
        self.units = units
        self.layers = []
        self.blocks = []
        self.entities = []

    def layer(self, name, color=7):
        self.layers += [(0, "LAYER"), (2, name), (70, 0), (62, color), (6, "CONTINUOUS")]

    def block(self, name, tags):
        self.blocks += [(0, "BLOCK"), (8, "0"), (2, name), (70, 0),
                        (10, 0.0), (20, 0.0), (30, 0.0), (3, name)]
        self.blocks += tags
        self.blocks += [(0, "ENDBLK"), (8, "0")]

    def add(self, tags):
        self.entities += tags

    def tags(self):
        out = [(0, "SECTION"), (2, "HEADER"), (9, "$ACADVER"), (1, self.version),
               (9, "$DWGCODEPAGE"), (3, self.codepage)]
        if self.units is not None:
            out += [(9, "$INSUNITS"), (70, self.units)]
        out += [(0, "ENDSEC"), (0, "SECTION"), (2, "TABLES"), (0, "TABLE"), (2, "LAYER")]
        out += self.layers
        out += [(0, "ENDTAB"), (0, "ENDSEC"), (0, "SECTION"), (2, "BLOCKS")]
        out += self.blocks
        out += [(0, "ENDSEC"), (0, "SECTION"), (2, "ENTITIES")]
        out += self.entities
        out += [(0, "ENDSEC"), (0, "EOF")]
        return out

    def text(self, encoding="utf-8"):
        parts = []
        for code, value in self.tags():
            if isinstance(value, float):
                value = repr(value)
            parts.append(f"{code:>3}\r\n{value}\r\n")
        return "".join(parts).encode(encoding)

    def binary(self):
        out = bytearray(b"AutoCAD Binary DXF\r\n\x1a\x00")
        for code, value in self.tags():
            out += struct.pack("<h", code)
            if isinstance(value, str):
                out += value.encode("utf-8") + b"\x00"
            elif 10 <= code <= 59 or 110 <= code <= 149 or 210 <= code <= 239 \
                    or 460 <= code <= 469 or 1010 <= code <= 1059:
                out += struct.pack("<d", float(value))
            elif 90 <= code <= 99 or 420 <= code <= 429 or 440 <= code <= 449 \
                    or 1071 == code:
                out += struct.pack("<i", int(value))
            elif 290 <= code <= 299:
                out += struct.pack("<B", int(value))
            else:
                out += struct.pack("<h", int(value))
        return bytes(out)


def line(x1, y1, x2, y2, layer="0"):
    return [(0, "LINE"), (8, layer), (10, float(x1)), (20, float(y1)), (30, 0.0),
            (11, float(x2)), (21, float(y2)), (31, 0.0)]


def circle(x, y, r, layer="0"):
    return [(0, "CIRCLE"), (8, layer), (10, float(x)), (20, float(y)), (30, 0.0),
            (40, float(r))]


def lwpolyline(points, layer="0", closed=False):
    tags = [(0, "LWPOLYLINE"), (8, layer), (90, len(points)), (70, 1 if closed else 0)]
    for x, y in points:
        tags += [(10, float(x)), (20, float(y))]
    return tags


def insert(name, x=0.0, y=0.0, columns=1, column_spacing=0.0, rotation=0.0):
    tags = [(0, "INSERT"), (8, "0"), (2, name), (10, float(x)), (20, float(y)), (30, 0.0),
            (50, float(rotation))]
    if columns != 1:
        tags += [(70, columns), (71, 1), (44, float(column_spacing)), (45, 0.0)]
    return tags


def big():
    """200 000 odcinków: 400 łamanych po 501 punktów (sinusoidy) i 2000 okręgów."""
    d = Dxf(units=4)
    d.layer("FALE", 3)
    d.layer("OKREGI", 1)
    for row in range(400):
        pts = [(i * 2.0, row * 10.0 + 4 * math.sin(i * 0.05 + row)) for i in range(501)]
        d.add(lwpolyline(pts, "FALE"))
    for k in range(2000):
        d.add(circle((k % 50) * 20 + 10, (k // 50) * 100 + 5, 3 + k % 5, "OKREGI"))
    return d


def geodesy():
    """Działki o bokach kilkunastu metrów w okolicy (7 512 000, 5 543 000) m."""
    d = Dxf(units=6)
    d.layer("DZIALKI", 7)
    d.layer("PUNKTY", 1)
    rnd = random.Random(2000)
    x0, y0 = 7512000.0, 5543000.0
    for i in range(30):
        for j in range(30):
            x, y = x0 + i * 20.0, y0 + j * 25.0
            pts = [(x + rnd.uniform(-0.3, 0.3), y + rnd.uniform(-0.3, 0.3)),
                   (x + 20 + rnd.uniform(-0.3, 0.3), y + rnd.uniform(-0.3, 0.3)),
                   (x + 20 + rnd.uniform(-0.3, 0.3), y + 25 + rnd.uniform(-0.3, 0.3)),
                   (x + rnd.uniform(-0.3, 0.3), y + 25 + rnd.uniform(-0.3, 0.3))]
            d.add(lwpolyline([(round(a, 3), round(b, 3)) for a, b in pts], "DZIALKI", True))
            # Znak graniczny 10 cm: widać go dopiero przy dużym powiększeniu.
            d.add(circle(round(pts[0][0], 3), round(pts[0][1], 3), 0.05, "PUNKTY"))
    return d


def nested():
    d = Dxf(units=4)
    d.block("B0", line(0, 0, 1, 1) + circle(0.5, 0.5, 0.3))
    for level in range(1, 13):
        d.block(f"B{level}", insert(f"B{level - 1}", columns=4,
                                    column_spacing=2.0 ** level, rotation=level * 3.0))
    d.add(insert("B12"))
    return d


def self_insert():
    d = Dxf()
    d.block("A", line(0, 0, 10, 0) + insert("A", 0, 1))
    d.block("X", line(0, 0, 5, 5) + insert("Y", 1, 0))
    d.block("Y", circle(0, 0, 2) + insert("X", 0, 1))
    d.add(insert("A") + insert("X", 20, 0) + line(-5, -5, 30, 15))
    return d


def spline_million():
    n = 1_000_000
    tags = [(0, "SPLINE"), (8, "0"), (70, 8), (71, 3), (72, n + 4), (73, n)]
    tags += [(40, float(max(0, min(n - 3, i - 3)))) for i in range(n + 4)]
    for i in range(n):
        tags += [(10, float(i)), (20, float(i % 13)), (30, 0.0)]
    d = Dxf()
    d.add(tags + line(0, 0, 100, 20))
    return d


def nan_numbers():
    d = Dxf()
    d.add(line(0, 0, 100, 50))
    d.add([(0, "LINE"), (8, "0"), (10, "nan"), (20, 0.0), (30, 0.0), (11, 1.0), (21, 1.0),
           (31, 0.0)])
    d.add([(0, "CIRCLE"), (8, "0"), (10, "1e300"), (20, 0.0), (30, 0.0), (40, 5.0)])
    d.add([(0, "CIRCLE"), (8, "0"), (10, 50.0), (20, 25.0), (30, 0.0), (40, "inf")])
    d.add([(0, "ARC"), (8, "0"), (10, 50.0), (20, 25.0), (30, 0.0), (40, 10.0),
           (50, "nan"), (51, 90.0)])
    return d


def r12_cp1250():
    d = Dxf(version="AC1009", codepage="ANSI_1250", units=4)
    d.add([(0, "TEXT"), (8, "0"), (10, 0.0), (20, 0.0), (30, 0.0), (40, 5.0),
           (1, "Zażółć gęślą jaźń %%c20")])
    d.add([(0, "POLYLINE"), (8, "0"), (66, 1), (10, 0.0), (20, 0.0), (30, 0.0), (70, 1),
           (0, "VERTEX"), (8, "0"), (10, 0.0), (20, -10.0), (30, 0.0), (42, 0.4142),
           (0, "VERTEX"), (8, "0"), (10, 60.0), (20, -10.0), (30, 0.0),
           (0, "VERTEX"), (8, "0"), (10, 60.0), (20, -30.0), (30, 0.0),
           (0, "SEQEND"), (8, "0")])
    return d


def dib(width, height):
    """BMP 24-bitowy bez nagłówka pliku: obrys i przekątna."""
    stride = (width * 3 + 3) & ~3
    header = struct.pack("<IiiHHIIiiII", 40, width, height, 1, 24, 0, stride * height,
                         2835, 2835, 0, 0)
    rows = bytearray()
    for y in range(height):
        row = bytearray()
        for x in range(width):
            edge = x < 2 or y < 2 or x >= width - 2 or y >= height - 2
            diagonal = abs(x * height / width - y) < 1.5
            row += b"\x00\x00\xc8" if edge or diagonal else b"\xff\xff\xff"
        row += b"\x00" * (stride - len(row))
        rows += row
    return header + bytes(rows)


def png(width, height):
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        for x in range(width):
            ring = abs(math.hypot(x - width / 2, y - height / 2) - height / 3) < 2
            raw += b"\x00\x3c\xc8" if ring else b"\xff\xff\xff"

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + \
            struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)

    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height,
                                                             8, 2, 0, 0, 0)) + \
        chunk(b"IDAT", zlib.compress(bytes(raw))) + chunk(b"IEND", b"")


SENTINEL = bytes([0x1F, 0x25, 0x6D, 0x07, 0xD4, 0x36, 0x28, 0x28,
                  0x9D, 0x57, 0xCA, 0x3F, 0x9D, 0x44, 0x10, 0x2B])


def dwg(version, images):
    """Nagłówek DWG: adres danych obrazu pod 0x0D, wartownik, rozmiar, wpisy."""
    image_at = 0x100
    entries = [(1, b"\x00" * 80)] + images
    table = 16 + 4 + 1 + 9 * len(entries)
    at = image_at + table
    head = bytearray(version.encode("ascii") + b"\x00" * (image_at - 6))
    struct.pack_into("<I", head, 0x0D, image_at if images else 0)
    body = bytearray(SENTINEL)
    body += struct.pack("<IB", table + sum(len(d) for _, d in entries), len(entries))
    for code, data in entries:
        body += struct.pack("<BII", code, at, len(data))
        at += len(data)
    for _, data in entries:
        body += data
    return bytes(head) + bytes(body) + b"\x00" * 4096


def main():
    if len(sys.argv) != 2:
        print(__doc__)
        sys.exit(2)
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)

    def write(name, data):
        with open(os.path.join(out, name), "wb") as f:
            f.write(data)
        print(f"{name}: {len(data)} B")

    b = big()
    write("duzy_200k.dxf", b.text())
    write("duzy_200k_bin.dxf", b.binary())
    write("geodezja.dxf", geodesy().text())
    write("zagniezdzone.dxf", nested().text())
    write("sam_siebie.dxf", self_insert().text())
    write("splajn_1m.dxf", spline_million().text())
    write("liczby_nan.dxf", nan_numbers().text())
    full = b.text()
    write("urwany.dxf", full[: len(full) // 2])
    rnd = random.Random(50)
    write("losowy.dxf", b"  0\r\nSECTION\r\n  2\r\nENTITIES\r\n" +
          bytes(rnd.randrange(256) for _ in range(200_000)))
    write("r12_cp1250.dxf", r12_cp1250().text("cp1250"))
    write("rysunek_bmp.dwg", dwg("AC1032", [(2, dib(180, 120))]))
    write("rysunek_png.dwg", dwg("AC1032", [(2, dib(180, 120)), (6, png(240, 160))]))
    write("rysunek_wmf.dwg", dwg("AC1018", [(3, b"\xd7\xcd\xc6\x9a" + b"\x00" * 60)]))
    write("rysunek_bez.dwg", dwg("AC1027", []))


if __name__ == "__main__":
    main()
