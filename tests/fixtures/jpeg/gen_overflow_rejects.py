#!/usr/bin/env python3
"""Generates the crafted overflow fixtures in tests/fixtures/jpeg/reject/.

Each file is a structurally valid JPEG whose entropy-coded data drives the
decoder's integer arithmetic far outside anything a real 8-bit JPEG can
produce. Before the range guards (BUG-047) each one aborted the process with
`event=int_overflow`; now each must be rejected (no image, no abort).

Usage: python3 tests/fixtures/jpeg/gen_overflow_rejects.py
"""
import os
import struct

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "reject")


def seg(marker, payload):
    return b"\xff" + bytes([marker]) + struct.pack(">H", len(payload) + 2) + payload


def dqt16(value):
    return seg(0xDB, bytes([0x10]) + struct.pack(">H", value) * 64)


def dqt8(value):
    return seg(0xDB, bytes([0x00]) + bytes([value]) * 64)


def sof(marker, width, height):
    return seg(marker, bytes([8]) + struct.pack(">HH", height, width) + bytes([1, 1, 0x11, 0]))


def dht(tc_th, symbol):
    # one code of length 1 (the code "0") for a single symbol
    counts = bytes([1]) + bytes(15)
    return seg(0xC4, bytes([tc_th]) + counts + bytes([symbol]))


def sos(ss, se, ahal):
    return seg(0xDA, bytes([1, 1, 0x00, ss, se, ahal]))


class Bits:
    def __init__(self):
        self.bits = []

    def put(self, value, n):
        for i in range(n - 1, -1, -1):
            self.bits.append((value >> i) & 1)

    def bytes(self):
        while len(self.bits) % 8:
            self.bits.append(1)
        out = bytearray()
        for i in range(0, len(self.bits), 8):
            b = 0
            for bit in self.bits[i:i + 8]:
                b = (b << 1) | bit
            out.append(b)
            if b == 0xFF:
                out.append(0)
        return bytes(out)


SOI = b"\xff\xd8"
EOI = b"\xff\xd9"


def write(name, data):
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, name), "wb") as f:
        f.write(data)


def baseline(dq, blocks, ac_symbol, ac_count):
    """Gray baseline image of `blocks` 8x8 blocks in a row. Each block: DC
    category 15 with diff +32767, then ac_count AC values of category 15
    (+32767) when ac_symbol is 0x0F, else an immediate EOB."""
    b = Bits()
    for _ in range(blocks):
        b.put(0, 1)            # DC symbol 15 (the only code)
        b.put(0x7FFF, 15)      # diff = +32767
        if ac_symbol == 0x0F:
            for _ in range(ac_count):
                b.put(0, 1)        # AC symbol 0x0F (run 0, size 15)
                b.put(0x7FFF, 15)  # +32767
        else:
            b.put(0, 1)        # EOB
    return (SOI + dq + sof(0xC0, 8 * blocks, 8) + dht(0x00, 15) + dht(0x10, ac_symbol)
            + sos(0, 63, 0x00) + b.bytes() + EOI)


def progressive_dc_first(al, dq=1):
    b = Bits()
    b.put(0, 1)
    b.put(0x7FFF, 15)
    return (SOI + dqt8(dq) + sof(0xC2, 8, 8) + dht(0x00, 15) + sos(0, 0, al) + b.bytes() + EOI)


def progressive_ac_first(al):
    # DC scan with a zero diff (symbol 0), then an AC scan with one huge value.
    d = Bits()
    d.put(0, 1)
    a = Bits()
    a.put(0, 1)
    a.put(0x7FFF, 15)
    return (SOI + dqt8(1) + sof(0xC2, 8, 8) + dht(0x00, 0) + dht(0x10, 0x0F)
            + sos(0, 0, 0x00) + d.bytes()
            + sos(1, 1, al) + a.bytes() + EOI)


def main():
    # DC prediction accumulates +32767 twice: 65534 * 65535 overflows int.
    write("overflow_dc_dequant.jpg", baseline(dqt16(65535), 2, 0x00, 0))
    # 63 AC coefficients of +32767 at quantizer 1: the IDCT row pass overflows.
    write("overflow_ac_idct.jpg", baseline(dqt8(1), 1, 0x0F, 63))
    # Same with the maximal 16-bit quantizer: the dequantized values are huge.
    write("overflow_ac_dequant.jpg", baseline(dqt16(65535), 1, 0x0F, 63))
    # Progressive DC first scan, Al = 13: 32767 << 13 overflows the IDCT.
    write("overflow_prog_dc_shift.jpg", progressive_dc_first(13))
    # Same with quantizer 255: the dequantization product itself overflows.
    write("overflow_prog_dc_dequant.jpg", progressive_dc_first(13, 255))
    # Progressive AC first scan, Al = 13.
    write("overflow_prog_ac_shift.jpg", progressive_ac_first(13))


if __name__ == "__main__":
    main()
