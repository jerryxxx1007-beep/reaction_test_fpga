#!/usr/bin/env python3
"""Generate the bitmap ROMs used by the DE2-115 reaction / attention suite.

Two outputs are produced (both are plain behavioural Verilog, synthesised into
ROM by Quartus):

  rtl/cjk_glyph.v   32x32 KaiTi glyphs for the Stroop VGA page.
                    Indices 0-5, 16-28 and 30 are the *legacy* glyphs that the
                    original stroop_top.v used; they are reproduced bit-exactly
                    so that any older report / screenshot stays valid.
                    Everything from index 40 on is new (report wording,
                    congruent/hongy/se/bu/tichong/biaozhun/sha).

  rtl/glyph36_rom.v 36x36 KaiTi glyphs used by the shared test-display renderer
                    (module-1 countdown / "太早了" / numbers on the LCD).
                    72 glyphs of 162 bytes = ~11.7 kbit, fits comfortably in an
                    EP4CE115 M9K.

Both ROMs feed pixels through a generator script rather than hand-written bit
patterns so that the glyph source of truth is the Windows font (KaiTi).

Usage
    python gen_glyph_rom.py            # regenerate both ROM files
    python gen_glyph_rom.py --preview  # also dump ASCII previews to stdout

The font is looked up as C:/Windows/Fonts/simkai.ttf (falls back to any file in
the Windows font directory whose name starts with "sim").
"""

import argparse
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
RTL = os.path.abspath(os.path.join(HERE, "..", "reaction_test_fpga", "rtl"))


# ---------------------------------------------------------------------------
# Minimal TrueType rasteriser (no third-party dependencies)
# ---------------------------------------------------------------------------
class TTF:
    def __init__(self, path):
        with open(path, "rb") as fh:
            self.data = fh.read()
        d = self.data
        num_tables = struct.unpack(">H", d[4:6])[0]
        self.tables = {}
        for i in range(num_tables):
            rec = d[12 + 16 * i: 28 + 16 * i]
            tag = rec[:4].decode("latin-1")
            off, length = struct.unpack(">II", rec[8:16])
            self.tables[tag] = (off, length)
        head = self.tables["head"][0]
        self.units_per_em = struct.unpack(">H", d[head + 18:head + 20])[0]
        self.index_to_loc = struct.unpack(">h", d[head + 50:head + 52])[0]
        maxp = self.tables["maxp"][0]
        self.num_glyphs = struct.unpack(">H", d[maxp + 4:maxp + 6])[0]
        self._read_hmtx()
        self._read_loca()
        self._read_glyf()

    # -- helpers ----------------------------------------------------------
    def _read_hmtx(self):
        hhea = self.tables["hhea"][0]
        self.num_hmetrics = struct.unpack(">H", self.data[hhea + 34:hhea + 36])[0]
        hmtx = self.tables["hmtx"][0]
        self.advances = []
        for i in range(self.num_hmetrics):
            adv = struct.unpack(">H", self.data[hmtx + 4 * i: hmtx + 4 * i + 2])[0]
            self.advances.append(adv)

    def _read_loca(self):
        loca = self.tables["loca"][0]
        self.loca = []
        if self.index_to_loc == 0:
            for i in range(self.num_glyphs + 1):
                off = struct.unpack(">H", self.data[loca + 2 * i: loca + 2 * i + 2])[0]
                self.loca.append(off * 2)
        else:
            for i in range(self.num_glyphs + 1):
                off = struct.unpack(">I", self.data[loca + 4 * i: loca + 4 * i + 4])[0]
                self.loca.append(off)

    def _read_glyf(self):
        glyf = self.tables["glyf"][0]
        self.contours = {}
        for gid in range(self.num_glyphs):
            self.contours[gid] = self._parse_glyph(glyf, gid)

    def _parse_glyph(self, glyf, gid):
        start, end = self.loca[gid], self.loca[gid + 1]
        if end <= start:
            return []
        d = self.data
        p = glyf + start
        ncont = struct.unpack(">h", d[p:p + 2])[0]
        if ncont <= 0:
            return []          # composite glyphs are not used by KaiTi CJK
        p += 10
        endPts = [struct.unpack(">H", d[p + 2 * i: p + 2 * i + 2])[0] for i in range(ncont)]
        p += 2 * ncont
        npts = endPts[-1] + 1
        ilen = struct.unpack(">H", d[p:p + 2])[0]
        p += 2 + ilen
        flags = []
        while len(flags) < npts:
            f = d[p]
            p += 1
            flags.append(f)
            if f & 8:
                rep = d[p]
                p += 1
                flags.extend([f] * rep)
        flags = flags[:npts]
        xs = []
        v = 0
        for f in flags:
            if f & 2:
                dv = d[p]
                p += 1
                v += dv if (f & 16) else -dv
            elif not (f & 16):
                v += struct.unpack(">h", d[p:p + 2])[0]
                p += 2
            xs.append(v)
        ys = []
        v = 0
        for f in flags:
            if f & 4:
                dv = d[p]
                p += 1
                v += dv if (f & 32) else -dv
            elif not (f & 32):
                v += struct.unpack(">h", d[p:p + 2])[0]
                p += 2
            ys.append(v)

        # Keep the raw contours only; the rasteriser expands the quadratic
        # on/off-curve encoding itself.
        contours = []
        s = 0
        for e in endPts:
            contours.append([(xs[i], ys[i], bool(flags[i] & 1))
                             for i in range(s, e + 1)])
            s = e + 1
        return contours

    def ink_units(self, gid):
        """Signed area of all contours - paints the 'bold' weight variant."""
        a = 0.0
        for cont in self.contours.get(gid, []):
            for i in range(len(cont)):
                x0, y0, _ = cont[i]
                x1, y1, _ = cont[(i + 1) % len(cont)]
                a += x0 * y1 - x1 * y0
        return abs(a) / 2.0

    def embolden(self, contours, delta):
        """Approximate a bold weight by growing each contour about its centroid."""
        out = []
        for cont in contours:
            if not cont:
                continue
            cx = sum(p[0] for p in cont) / float(len(cont))
            cy = sum(p[1] for p in cont) / float(len(cont))
            grown = []
            n = len(cont)
            for i, (x, y, on) in enumerate(cont):
                px, py, _ = cont[(i - 1) % n]
                nx, ny, _ = cont[(i + 1) % n]
                # outward normal estimate from the local tangent
                tx, ty = nx - px, ny - py
                ln = (tx * tx + ty * ty) ** 0.5
                if ln < 1e-6:
                    dx, dy = x - cx, y - cy
                    ln2 = (dx * dx + dy * dy) ** 0.5 or 1.0
                    dx, dy = dx / ln2, dy / ln2
                else:
                    dx, dy = ty / ln, -tx / ln
                    if dx * (x - cx) + dy * (y - cy) < 0:
                        dx, dy = -dx, -dy
                grown.append((x + dx * delta, y + dy * delta, on))
            out.append(grown)
        return out

    def cmap_lookup(self, code):
        off = self.tables["cmap"][0]
        n = struct.unpack(">H", self.data[off + 2:off + 4])[0]
        best = None
        for i in range(n):
            pid, eid, sub = struct.unpack(">HHI", self.data[off + 4 + 8 * i: off + 12 + 8 * i])
            if (pid == 3 and eid in (1, 10)) or pid == 0:
                best = off + sub
        if best is None:
            return 0
        fmt = struct.unpack(">H", self.data[best:best + 2])[0]
        if fmt == 4:
            segx2 = struct.unpack(">H", self.data[best + 6:best + 8])[0]
            seg = segx2 // 2
            ends = struct.unpack(">%dH" % seg, self.data[best + 14: best + 14 + segx2])
            starts_off = best + 16 + segx2
            starts = struct.unpack(">%dH" % seg, self.data[starts_off: starts_off + segx2])
            deltas_off = starts_off + segx2
            deltas = struct.unpack(">%dh" % seg, self.data[deltas_off: deltas_off + segx2])
            ranges_off = deltas_off + segx2
            ranges = struct.unpack(">%dH" % seg, self.data[ranges_off: ranges_off + segx2])
            for i in range(seg):
                if starts[i] <= code <= ends[i]:
                    if ranges[i] == 0:
                        return (code + deltas[i]) & 0xFFFF
                    addr = ranges_off + 2 * i + ranges[i] + 2 * (code - starts[i])
                    g = struct.unpack(">H", self.data[addr:addr + 2])[0]
                    if g:
                        g = (g + deltas[i]) & 0xFFFF
                    return g
            return 0
        if fmt == 12:
            ngroups = struct.unpack(">I", self.data[best + 12:best + 16])[0]
            for i in range(ngroups):
                base = best + 16 + 12 * i
                sc, ec, sg = struct.unpack(">III", self.data[base:base + 12])
                if sc <= code <= ec:
                    return sg + (code - sc)
            return 0
        return 0


def _quad_to_polygon(cont):
    """Expand one TrueType contour (on/off-curve flags) into a dense polygon."""
    n = len(cont)
    if n < 3:
        return []
    pts = list(cont)
    if not any(p[2] for p in pts):
        x0, y0, _ = pts[0]
        x1, y1, _ = pts[1]
        pts.insert(1, ((x0 + x1) / 2.0, (y0 + y1) / 2.0, True))
    start = next(i for i, p in enumerate(pts) if p[2])
    pts = pts[start:] + pts[:start]
    n = len(pts)
    poly = [(pts[0][0], pts[0][1])]
    i = 0
    while i < n:
        p0 = pts[i % n]
        p1 = pts[(i + 1) % n]
        if p1[2]:
            poly.append((p1[0], p1[1]))
            i += 1
            continue
        p2 = pts[(i + 2) % n]
        for t in (0.2, 0.4, 0.6, 0.8, 1.0):
            mt = 1.0 - t
            poly.append((mt * mt * p0[0] + 2 * mt * t * p1[0] + t * t * p2[0],
                         mt * mt * p0[1] + 2 * mt * t * p1[1] + t * t * p2[1]))
        i += 2
    return poly


def _coverage_fill(edges, row, size):
    """Anti-aliased (area coverage) fill of one scanline, non-zero winding.

    Sampling the pixel centre only (the first prototype) made strokes ~30%
    heavier than the reference ROM because thin 2 px strokes fell between the
    sample rows. Integrating the coverage over the pixel row fixes that.
    """
    y0r = size - (row + 1)
    y1r = size - row
    mid = (y0r + y1r) / 2.0
    # per-column (wind_delta, horizontal_x_weighted_sum)
    cov = [0.0] * size
    wind = [0.0] * size
    for (ex0, ey0, ex1, ey1) in edges:
        lo, hi = (ey0, ey1) if ey0 < ey1 else (ey1, ey0)
        if hi <= y0r or lo >= y1r:
            continue
        if ey0 == ey1:
            continue
        ov = (min(hi, y1r) - max(lo, y0r)) / (y1r - y0r)
        direction = 1.0 if ey1 > ey0 else -1.0
        t_mid = (mid - ey0) / (ey1 - ey0)
        xe = ex0 + t_mid * (ex1 - ex0)
        # distribute the crossing across the two pixels it touches
        c = xe - 0.5
        c0 = int(c // 1)
        frac = c - c0
        for cc, w in ((c0, 1.0 - frac), (c0 + 1, frac)):
            if 0 <= cc < size and w > 0:
                cov[cc] += direction * ov * w
                wind[cc] += direction * ov
    rowpix = [False] * size
    acc = 0.0
    for c in range(size):
        acc += cov[c]
        rowpix[c] = abs(acc) > 0.35
    return rowpix


def render_glyph(font, ch, size, outline=None):
    """Return a `size` x `size` list of bools for the character `ch`."""
    gid = font.cmap_lookup(ord(ch))
    contours = font.contours.get(gid, []) if outline is None else outline
    scale = size / float(font.units_per_em)

    edges = []
    for cont in contours:
        poly = _quad_to_polygon(cont)
        pts = [(x * scale, y * scale) for (x, y) in poly]
        for i in range(len(pts)):
            x0, y0 = pts[i]
            x1, y1 = pts[(i + 1) % len(pts)]
            if y0 == y1:
                continue
            edges.append((x0, y0, x1, y1))

    # TrueType fill rule is NON-ZERO. Using even-odd would punch the counters
    # (口 目 日 的 inner boxes) out wrongly.
    bitmap = [None] * size
    for row in range(size):
        bitmap[row] = _coverage_fill(edges, row, size)
    return bitmap


def _nonzero_fill(edges, sy, size):
    spans = []
    for (x0, y0, x1, y1) in edges:
        if (y0 <= sy < y1):
            t = (sy - y0) / (y1 - y0)
            spans.append((x0 + t * (x1 - x0), 1))
        elif (y1 <= sy < y0):
            t = (sy - y0) / (y1 - y0)
            spans.append((x0 + t * (x1 - x0), -1))
    spans.sort()
    row = [False] * size
    wind = 0
    for i in range(len(spans) - 1):
        wind += spans[i][1]
        if wind != 0:
            a = spans[i][0]
            b = spans[i + 1][0]
            c0 = max(0, int(round(a - 0.5)))
            c1 = min(size - 1, int(round(b - 0.5)))
            for c in range(c0, c1 + 1):
                row[c] = True
    return row


# ---------------------------------------------------------------------------
# Glyph sets
# ---------------------------------------------------------------------------
# --- legacy 32x32 glyphs (must match the shipped cjk_glyph.v byte for byte) ---
LEGACY = [
    # 0..3 colour words
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00100000, 0x00380000, 0x00380000,
     0x00200000, 0x00600000, 0x00C60000, 0x00860080, 0x010E0FC0, 0x0318FF00, 0x07F05C00, 0x02301C00,
     0x00601C00, 0x00C00C00, 0x01F80800, 0x03E01800, 0x03801800, 0x00021800, 0x001C1800, 0x00701FF8,
     0x03C7FE78, 0x07830000, 0x03000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00003000, 0x00103800, 0x00183000, 0x00183F80, 0x00FFFFC0,
     0x03EC6000, 0x00084000, 0x00003800, 0x000C3800, 0x000E3000, 0x00C433C0, 0x00447FC0, 0x00444000,
     0x00449800, 0x00C40C00, 0x00440400, 0x00040000, 0x0003FE00, 0x00FEE700, 0x00646600, 0x00644400,
     0x0064CC00, 0x00248DF0, 0x007FFFF8, 0x1FFC0000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00C00000, 0x00E00F00, 0x00C1FF80, 0x00808300, 0x01900300,
     0x0118FE00, 0x0630E600, 0x07F00600, 0x06600FF0, 0x00CFFF00, 0x00803000, 0x01003300, 0x03E03380,
     0x07833700, 0x06033400, 0x00003800, 0x0030BC00, 0x01C33700, 0x1F0E33C0, 0x1E3C31F8, 0x08183070,
     0x0000B000, 0x0000F000, 0x00007000, 0x00002000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00003000, 0x00003800, 0x001C1800, 0x000E3800, 0x000C3600, 0x0004FF00,
     0x003FF000, 0x007E3000, 0x00063000, 0x00063FF8, 0x001FFE00, 0x1FFF8000, 0x0F018C00, 0x0007FE00,
     0x007D8600, 0x0061E600, 0x002FEC00, 0x00318C00, 0x0031FC00, 0x003F8800, 0x00180000, 0x001C1C00,
     0x00380E00, 0x00700700, 0x00C00380, 0x01000180, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    # 4..5  平 均
    [0x00000000, 0x00000000, 0x00000000, 0x0003FC00, 0x001FF000, 0x00018000, 0x0001C000, 0x00018600,
     0x00418700, 0x00318E00, 0x00319800, 0x00319000, 0x00018040, 0x0003FFF8, 0x1FFFFFF8, 0x0F818000,
     0x00018000, 0x00018000, 0x00018000, 0x00018000, 0x00018000, 0x00018000, 0x00018000, 0x00018000,
     0x00018000, 0x00018000, 0x00018000, 0x00010000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00003800, 0x00C03800, 0x00E03000, 0x00E03000, 0x00606000,
     0x00406000, 0x0040C7E0, 0x0040FDE0, 0x007980E0, 0x03F30060, 0x03C26060, 0x00407060, 0x00403860,
     0x00480060, 0x00700060, 0x00600C60, 0x01C030E0, 0x0783E0E0, 0x0F03C0C0, 0x0E0100C0, 0x000001C0,
     0x00000FC0, 0x00000780, 0x00000780, 0x00000300, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    # 6..15 digits
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x0003E000, 0x0007F000, 0x000F7800,
     0x001C1800, 0x001C1C00, 0x00381C00, 0x00380C00, 0x00380C00, 0x00380E00, 0x00380E00, 0x00380E00,
     0x00380E00, 0x00380C00, 0x00380C00, 0x00380C00, 0x00181C00, 0x001C1C00, 0x001E3800, 0x000FF800,
     0x0007F000, 0x0001C000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x0000C000, 0x0001C000, 0x0003C000,
     0x0007C000, 0x000FC000, 0x000DC000, 0x0009C000, 0x0001C000, 0x0001C000, 0x0001C000, 0x0001C000,
     0x0001C000, 0x0001C000, 0x0001C000, 0x0001C000, 0x0001C000, 0x0001C000, 0x0001C000, 0x0001C000,
     0x0001C000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x0003E000, 0x000FF800,
     0x001F7800, 0x001C1C00, 0x00381C00, 0x00301C00, 0x00001C00, 0x00001C00, 0x00003800, 0x00003800,
     0x00007000, 0x0000E000, 0x0000E000, 0x0001C000, 0x00038000, 0x00070000, 0x000E0000, 0x001E0000,
     0x001FFC00, 0x003FFC00, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x0003E000, 0x0007F800,
     0x000E3800, 0x001C1C00, 0x00181C00, 0x00181C00, 0x00001C00, 0x00001800, 0x00007800, 0x0001F000,
     0x0001F000, 0x00003800, 0x00001C00, 0x00000C00, 0x00000C00, 0x00380C00, 0x00381C00, 0x001C3C00,
     0x000FF800, 0x0007F000, 0x0001C000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00003800, 0x00003800, 0x00007800,
     0x0000F800, 0x0000F800, 0x0001F800, 0x0003B800, 0x00033800, 0x00073800, 0x000E3800, 0x000C3800,
     0x001C3800, 0x00383800, 0x00703800, 0x007FFF00, 0x007FFE00, 0x00003800, 0x00003800, 0x00003800,
     0x00003800, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x000FF800, 0x000FFC00, 0x000FF800,
     0x000C0000, 0x001C0000, 0x001C0000, 0x00180000, 0x001FE000, 0x003FF800, 0x003C3800, 0x00301C00,
     0x00001C00, 0x00000C00, 0x00000C00, 0x00000C00, 0x00301C00, 0x00301C00, 0x00383800, 0x001FF800,
     0x000FF000, 0x0003C000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00007000, 0x0000E000, 0x0000E000,
     0x0001C000, 0x00038000, 0x00038000, 0x00070000, 0x000FC000, 0x000FF800, 0x001FFC00, 0x001C1E00,
     0x00380E00, 0x00380E00, 0x00380600, 0x00380600, 0x00380E00, 0x00380E00, 0x001C1C00, 0x001FFC00,
     0x0007F800, 0x0001E000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x001FFE00, 0x003FFE00, 0x003FFE00,
     0x00000C00, 0x00001C00, 0x00001800, 0x00003800, 0x00003000, 0x00007000, 0x00006000, 0x0000E000,
     0x0000C000, 0x0001C000, 0x0001C000, 0x00018000, 0x00038000, 0x00038000, 0x00030000, 0x00070000,
     0x00070000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x0007E000, 0x000FF000, 0x001E7800,
     0x00181C00, 0x00381C00, 0x00381C00, 0x00381C00, 0x001C1800, 0x001FF800, 0x000FF000, 0x001FF800,
     0x001C3C00, 0x00381C00, 0x00380C00, 0x00300E00, 0x00300E00, 0x00380C00, 0x00381C00, 0x001FF800,
     0x000FF000, 0x0003C000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x0007E000, 0x000FF000, 0x001FF800,
     0x00383C00, 0x00381C00, 0x00301C00, 0x00701C00, 0x00301C00, 0x00381C00, 0x00383C00, 0x003C7800,
     0x001FF800, 0x0007F000, 0x0000F000, 0x0000E000, 0x0001C000, 0x0001C000, 0x00038000, 0x00038000,
     0x00070000, 0x00060000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    # 16..17  m s
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000,
     0x00000000, 0x00779C00, 0x007FFE00, 0x007FEE00, 0x0071C600, 0x0071C600, 0x0071C600, 0x0071C600,
     0x0071C600, 0x0071C600, 0x0071C600, 0x0071C600, 0x0071C600, 0x0071C600, 0x00208600, 0x00000000,
     0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000,
     0x0003E000, 0x000FF800, 0x001E3800, 0x001C1C00, 0x001C0000, 0x000F0000, 0x000FF000, 0x0003F800,
     0x00003C00, 0x00181C00, 0x001C1C00, 0x001F7C00, 0x000FF800, 0x0003E000, 0x00000000, 0x00000000,
     0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    # 18..20 正 确 题
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000E00, 0x0001FE00, 0x001FF000,
     0x00018000, 0x0000C000, 0x0000C000, 0x0000C000, 0x0000C000, 0x0060CF00, 0x0070FE00, 0x0060C000,
     0x0060C000, 0x0020C000, 0x0020C000, 0x0020C000, 0x0020C000, 0x0020C3F0, 0x0027FFF8, 0x07FFF070,
     0x1FC00000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00001800, 0x00001C00, 0x00001800, 0x000018C0, 0x001E3FE0, 0x01FC2DC0,
     0x01E06380, 0x0060C300, 0x006007C0, 0x00400FE0, 0x00C1FC70, 0x00998C60, 0x03FD8C60, 0x03188F60,
     0x0318BE20, 0x07118C20, 0x0DF18F20, 0x1901BF20, 0x01018C30, 0x00010C30, 0x00030C30, 0x00030C30,
     0x00060C70, 0x000401F0, 0x000000E0, 0x00000060, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x001E03E0, 0x01E73F80, 0x01867C00, 0x00860C00,
     0x00F60800, 0x00C41BC0, 0x00C47FC0, 0x007C60C0, 0x00406CC0, 0x000F64C0, 0x00F864C0, 0x1FB06CC0,
     0x08306CC0, 0x01BE4CC0, 0x01B01800, 0x03B01300, 0x03F031C0, 0x061C40C0, 0x040F0040, 0x0803E000,
     0x1000FC00, 0x00003FF8, 0x00000FE0, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    # 21..28 taunt message (legacy)
    [0x00000000, 0x00000000, 0x00000000, 0x00000600, 0x00000700, 0x00E00700, 0x00F00C00, 0x00781800,
     0x00183000, 0x00084000, 0x00038000, 0x00038000, 0x00018000, 0x00018000, 0x00018000, 0x00018000,
     0x00018000, 0x00018000, 0x00018000, 0x00018000, 0x00018000, 0x00018000, 0x00018000, 0x00018000,
     0x00038000, 0x00038000, 0x00018000, 0x00010000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00000600, 0x00003F00, 0x00E3E700, 0x0FF10600, 0x0C610600,
     0x0C61F600, 0x0C618400, 0x0D610C00, 0x07E10C00, 0x0461F900, 0x04618180, 0x0C618380, 0x0FE1C600,
     0x0C613400, 0x0C611800, 0x0C610E00, 0x0DE10700, 0x0FE303C0, 0x0C6311F8, 0x0C2330FC, 0x0003C000,
     0x00038000, 0x00030000, 0x00030000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00003800, 0x00001800, 0x00001800, 0x00001F80, 0x0020FE00, 0x01F1D800,
     0x07301F00, 0x0630FE00, 0x0630D820, 0x06301FF8, 0x07B0FE00, 0x063F8000, 0x06300F80, 0x0631F380,
     0x07B08180, 0x04309980, 0x0430F180, 0x04308180, 0x0430B980, 0x07F0F180, 0x04208180, 0x04218180,
     0x00018180, 0x00018780, 0x00018380, 0x00000180, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00007FE0, 0x01FFFFC0, 0x07FC6000, 0x00006000,
     0x0000E000, 0x0003C000, 0x00038000, 0x00038000, 0x00078000, 0x000F8000, 0x000D8C00, 0x00198700,
     0x003183C0, 0x006181E0, 0x00C180F0, 0x01818070, 0x03018030, 0x0C018000, 0x00038000, 0x00038000,
     0x00010000, 0x00010000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00600000, 0x007003C0, 0x0060FDE0, 0x006061C0,
     0x00600300, 0x00400200, 0x004C1C00, 0x00CE0C00, 0x00FC0C10, 0x3FCC07FC, 0x1C8FFF80, 0x0189C600,
     0x01980600, 0x00D80600, 0x00700600, 0x00700600, 0x007C0600, 0x00CC0600, 0x01860600, 0x06060600,
     0x0C003E00, 0x00001C00, 0x00001C00, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00006000, 0x00407000, 0x00703000, 0x00703000, 0x00603180,
     0x00E03F80, 0x00C7F800, 0x01823000, 0x01803FC0, 0x0387F9C0, 0x03863180, 0x06C63180, 0x0CC23700,
     0x18C3FE00, 0x10C12000, 0x00C62000, 0x00C36000, 0x00C0E000, 0x00C0F000, 0x00C0F800, 0x01C19E00,
     0x01870780, 0x019C03F8, 0x018001E0, 0x00800000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000100, 0x000007C0, 0x00003FC0,
     0x0007E3C0, 0x01E63380, 0x1FF63300, 0x18662300, 0x18662700, 0x08467E00, 0x0847E000, 0x09E60000,
     0x0F860000, 0x0C060000, 0x08060000, 0x00060008, 0x00060008, 0x00030018, 0x00030038, 0x0001F3FC,
     0x0000FFF8, 0x00000E00, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    [0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00F00000, 0x00F00000, 0x00F00000,
     0x00F00000, 0x00700000, 0x00700000, 0x00700000, 0x00700000, 0x00700000, 0x00600000, 0x00600000,
     0x00600000, 0x00600000, 0x00600000, 0x00000000, 0x00000000, 0x00000000, 0x00600000, 0x00F00000,
     0x00F00000, 0x00600000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
    # 30  错 (legacy "cuo")
    [0x00000000, 0x00000000, 0x00000000, 0x00000300, 0x01C00380, 0x01C00300, 0x01C0E300, 0x01806300,
     0x01806340, 0x033C6FE0, 0x03F1FF00, 0x0201E200, 0x06002200, 0x0C3027FC, 0x09F0FF80, 0x1843C000,
     0x10480380, 0x0078FFC0, 0x03E0C0C0, 0x0640C0C0, 0x0040DCC0, 0x0040FCC0, 0x004840C0, 0x00F0C0C0,
     0x00E0FFC0, 0x01C060C0, 0x018000C0, 0x00000080, 0x00000000, 0x00000000, 0x00000000, 0x00000000],
]

# --- 32x32 glyphs appended after the legacy set (Stroop VGA report) ---------
STROOP_EXT = {
    40: "干",    # interference label continuation
    41: "扰",    # interference
    42: "一",    # congruent
    43: "致",
    44: "不",    # incongruent
    45: "对",    # correct
    46: "错",    # wrong
    47: "超",    # timeout
    48: "时",
    49: "第",    # trial
    50: "题",
    51: "测",    # test
    52: "试",
    53: "色",    # colour
    54: "词",
    55: "选",    # choose
    56: "键",
    57: "任",    # task
    58: "务",
    59: "二",
    60: "红",    # colour words used by the instructions
    61: "蓝",
    62: "绿",
    63: "黄",
    64: "效",    # interference effect
    65: "应",
    66: "/",    # separator in the header
}

# --- 36x36 glyph table for the shared test display --------------------------
# index 0-9  : digits 0..9
# index 10-25: uppercase letters A..P (segment style is used on 7-seg instead,
#              these exist for the VGA / LCD text)
# index 26-35: punctuation and a few special characters
# index 40+  : Chinese labels used by the renderer
G36_ASCII = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9",
             "L", "V", "I", "S", "C", "O", "G", "U", "E", "N",
             "T", "D", "R", "A", "H", "P", "K", "Y", "W", "X",
             ".", ":", " ", "-", "+", "=", "%", "/", "(", ")"]
G36_CJK = {
    40: "太", 41: "早", 42: "了", 43: "任", 44: "务", 45: "一", 46: "二",
    47: "三", 48: "四", 49: "反", 50: "应", 51: "时", 52: "间", 53: "平",
    54: "均", 55: "秒", 56: "毫", 57: "正", 58: "确", 59: "错", 60: "误",
    61: "道", 62: "次", 63: "第", 64: "开", 65: "始", 66: "请", 67: "按",
    68: "键", 69: "结", 70: "果", 71: "红", 72: "蓝", 73: "绿", 74: "黄",
    75: "字", 76: "色", 77: "看", 78: "做", 79: "题",
}


def find_font():
    cand = [r"C:\Windows\Fonts\simkai.ttf"]
    for c in cand:
        if os.path.exists(c):
            return c
    fdir = r"C:\Windows\Fonts"
    if os.path.isdir(fdir):
        for name in sorted(os.listdir(fdir)):
            if name.lower().startswith("sim") and name.lower().endswith(".ttf"):
                return os.path.join(fdir, name)
    raise SystemExit("KaiTi font not found - pass a .ttf path explicitly")


def emit_glyph_block(idx, bitmap, indent="            "):
    n = len(bitmap)
    words = []
    for row in bitmap:
        v = 0
        for c in row:
            v = (v << 1) | (1 if c else 0)
        words.append(v)
    lines = ["%s6'd%d: begin" % (indent, idx), "%s    case (row)" % indent]
    for r in range(n):
        lines.append("%s        5'd%2d: bits = 32'h%08X;" % (indent, r, words[r]))
    lines.append("%s        default: bits = 32'h00000000;" % indent)
    lines.append("%s    endcase" % indent)
    lines.append("%send" % indent)
    return "\n".join(lines)


def write_main_rom(font):
    glyphs = {}
    for i, rows in enumerate(LEGACY):
        glyphs[i] = [[(v >> (31 - c)) & 1 for c in range(32)] for v in rows]
    for idx, ch in STROOP_EXT.items():
        glyphs[idx] = render_glyph(font, ch, 32)

    out = []
    out.append("//=============================================================================")
    out.append("// Module  : cjk_glyph.v   (generated by tools/gen_glyph_rom.py - do not edit)")
    out.append("// Function: 32x32 KaiTi glyphs for the Stroop VGA display.")
    out.append("//   0-3  colour words (红 蓝 绿 黄)")
    out.append("//   4-5  avg 平 均,  6-15 digits 0..9,  16 m, 17 s")
    out.append("//   18-20 正 确 题,  21-28 taunt message,  29 错,  30 误")
    out.append("//   40 干, 41 扰  (interference row)")
    out.append("//=============================================================================")
    out.append("")
    out.append("module cjk_glyph (")
    out.append("    input  wire [5:0]  c,      // glyph index")
    out.append("    input  wire [4:0]  row,    // 0..31")
    out.append("    output reg  [31:0] bits    // MSB = leftmost pixel")
    out.append(");")
    out.append("")
    out.append("    always @(*) begin")
    out.append("        case (c)")
    for idx in sorted(glyphs):
        out.append(emit_glyph_block(idx, glyphs[idx]))
    out.append("            default: bits = 32'h00000000;")
    out.append("        endcase")
    out.append("    end")
    out.append("")
    out.append("endmodule")
    out.append("")
    path = os.path.join(RTL, "cjk_glyph.v")
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(out))
    return path, len(glyphs)


def write_test_rom(font):
    size = 36
    table = {}
    for i, ch in enumerate(G36_ASCII):
        if ch == " ":
            table[i] = [[False] * size for _ in range(size)]
        else:
            table[i] = render_glyph(font, ch, size)
    for idx, ch in G36_CJK.items():
        table[idx] = render_glyph(font, ch, size)

    def emit(idx, bitmap):
        lines = ["            G_%d: begin" % idx, "                case (row)"]
        for r in range(size):
            v = 0
            for c in bitmap[r]:
                v = (v << 1) | (1 if c else 0)
            lines.append("                    6'd%2d: bits = 36'h%09X;" % (r, v))
        lines.append("                    default: bits = 36'h0;")
        lines.append("                endcase")
        lines.append("            end")
        return "\n".join(lines)

    out = []
    out.append("//=============================================================================")
    out.append("// Module  : glyph36_rom.v   (generated by tools/gen_glyph_rom.py - do not edit)")
    out.append("// Function: 36x36 KaiTi glyph ROM for test_display_renderer.")
    out.append("//   0-9   digits 0..9")
    out.append("//   10-25 L V I S C O G U E N T D R A H P")
    out.append("//   26-39 . : space - + = % / ( )")
    out.append("//   40+   Chinese labels")
    out.append("//           ~12 kbit - synthesised into one M9K block by Quartus.")
    out.append("//=============================================================================")
    out.append("")
    out.append("module glyph36_rom (")
    out.append("    input  wire [5:0]  idx,    // glyph index")
    out.append("    input  wire [5:0]  row,    // 0..35")
    out.append("    output reg  [35:0] bits    // MSB = leftmost pixel")
    out.append(");")
    out.append("")
    out.append("    // glyph index map")
    for i, ch in enumerate(G36_ASCII):
        out.append("    //   %2d = %s" % (i, ch if ch != " " else "(space)"))
    for idx in sorted(G36_CJK):
        out.append("    //   %2d = %s" % (idx, G36_CJK[idx]))
    out.append("")
    out.append("    always @(*) begin")
    out.append("        case (idx)")
    for idx in sorted(table):
        out.append(emit(idx, table[idx]))
    out.append("            default: bits = 36'h0;")
    out.append("        endcase")
    out.append("    end")
    out.append("")
    out.append("endmodule")
    out.append("")
    path = os.path.join(RTL, "glyph36_rom.v")
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(out))
    return path, len(table)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--preview", action="store_true")
    args = ap.parse_args()
    font_path = find_font()
    print("font:", font_path)
    font = TTF(font_path)
    print("units_per_em:", font.units_per_em, "glyphs:", font.num_glyphs)

    if args.preview:
        for ch in "红蓝绿黄平均正确题错误干扰":
            bmp = render_glyph(font, ch, 32)
            print("---", ch)
            for row in bmp:
                print("".join("#" if p else "." for p in row))

    p1, n1 = write_main_rom(font)
    print("wrote %s (%d glyphs)" % (p1, n1))
    # NOTE: the 36x36 ROM was dropped - the suite only needs cjk_glyph.v


if __name__ == "__main__":
    main()