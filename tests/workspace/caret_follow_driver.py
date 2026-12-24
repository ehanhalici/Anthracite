"""Caret follow: keyboard caret motions and edits scroll the least amount that shows the caret row.

Usage: caret_follow_driver.py CARET_FOLLOW_CONTRACTS

Writes the fixtures and runs the contract binary (tests/workspace/caret_follow_contracts.dats):
  small.md  under the deferred-wrap size (every line exact): short lines, two paragraphs that
            wrap into several rows, an H2 heading with its top pad, a tall image, a heading
            section the contract folds;
  short.md  shorter than the pane (nothing may scroll);
  embeds.md an embed, an image or display math on nearly every line, hedef.md what they show;
  large.md  far above the deferred-wrap size: rows away from the view stay placeholders until
            background frames shape them.
Passes the line numbers of the paragraph, heading, image and fold lines. Exit 77 (skip)
without an X display.
"""
import os
import struct
import subprocess
import sys
import tempfile
import zlib
from pathlib import Path

PARAGRAPH = ("Uzun bir paragraf satırı **kalın** ve *eğik* sözcüklerle [[not|bağlantı]] içerir; "
             "sarma birden çok görsel satır üretmelidir, imleç her satırda ayrı bir yükseklikte "
             "durur ve görünüm mantıksal satıra değil görsel satıra göre kaymalıdır. çğıöşü.")
DEFER_MIN_BYTES = 4096


def small():
    lines = ["# Kılavuz notu", ""]
    marks = {}
    for i in range(14):
        lines += [f"Satır {i} kısa.", ""]
    marks["wrap"] = len(lines)
    lines += [PARAGRAPH, ""]
    for i in range(14, 24):
        lines += [f"Satır {i} kısa.", ""]
    marks["heading"] = len(lines)
    lines += ["## Ara başlık", ""]
    for i in range(24, 30):
        lines += [f"Satır {i} kısa.", ""]
    marks["image"] = len(lines)
    lines += ["![resim](resim.png)", ""]
    for i in range(30, 40):
        lines += [f"Satır {i} kısa.", ""]
    marks["fold"] = len(lines)
    lines += ["## Katlanan bölüm", ""] + [f"Gövde {i} katlanınca gizlenir." for i in range(12)] + [""]
    lines += ["## Son bölüm", ""]
    for i in range(40, 56):
        lines += [f"Satır {i} kısa.", ""]
    lines += [PARAGRAPH, ""]
    for i in range(56, 70):
        lines += [f"Satır {i} kısa.", ""]
    text = "\n".join(lines) + "\n"
    assert len(text.encode()) < DEFER_MIN_BYTES, len(text.encode())
    return text, marks


def short():
    return "# Kısa not\n\nİki satır.\nÜç satır.\n"


# Every line but the first and the last two holds something drawn taller than a row: list items
# that are embeds (also nested, and beside other text), an embed and an image of their own line,
# display math on one line and on three.
EMBEDS = ["# Sabah", "- [ ] ![[hedef#^tr|hedef]]", "- [ ] ![[hedef#^tr|hedef]]", "- [ ]  ![[hedef#^tr]] (iman)",
          "\t- [ ] ![[hedef#^tr|iç]]", "![[hedef]]", "![resim](resim.png)", "$$\\frac{a}{b}$$",
          "$$", "\\frac{a}{b}", "$$", "## Akşam", "- [ ] ![[hedef#^tr|hedef]]", "Sonraki satır.",
          "Son satır."]
TARGET = "# Hedef\n\n" + "\n".join(f"Hedefin {i}. satırı." for i in range(6)) + "\n^tr\n\nSon.\n"


def large():
    parts = []
    for i in range(1200):
        if i % 40 == 0:
            parts += [f"## Bölüm {i // 40}", ""]
        parts += [f"Satır {i}: " + PARAGRAPH[: 40 + 23 * (i % 11)], ""]
    text = "\n".join(parts) + "\n"
    assert len(text.encode()) > 40 * DEFER_MIN_BYTES
    return text


def png(width, height):
    """A small opaque RGB image (filter byte 0 per row)."""
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    rows = b"".join(b"\x00" + b"".join(bytes((x * 7 % 256, y * 9 % 256, 128)) for x in range(width))
                    for y in range(height))
    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")


def main():
    binary = sys.argv[1]
    with tempfile.TemporaryDirectory(prefix="anthracite-caret-follow-") as root:
        base = Path(root)
        text, marks = small()
        (base / "small.md").write_text(text, encoding="utf-8")
        (base / "short.md").write_text(short(), encoding="utf-8")
        (base / "large.md").write_text(large(), encoding="utf-8")
        (base / "embeds.md").write_text("\n".join(EMBEDS), encoding="utf-8")
        (base / "hedef.md").write_text(TARGET, encoding="utf-8")
        (base / "resim.png").write_bytes(png(60, 160))
        config = base / "config"
        config.mkdir()
        env = dict(os.environ, ANTHRACITE_CONFIG_DIR=str(config), LP_NUM_THREADS="0")
        args = [binary, str(base), str(marks["wrap"]), str(marks["heading"]), str(marks["image"]),
                str(marks["fold"])]
        result = subprocess.run(args, env=env, capture_output=True, text=True, timeout=1200)
        if result.returncode == 77:
            print("SKIP: no X display")
            return 77
        lines = result.stdout.splitlines()
        for line in lines:
            if line.startswith(("event=caret_follow_failure", "event=caret_follow_")):
                print(line)
        if result.returncode != 0:
            print(result.stderr[-3000:])
        print(f"caret_follow_driver rc={result.returncode}")
        return 1 if result.returncode != 0 else 0


if __name__ == "__main__":
    sys.exit(main())
