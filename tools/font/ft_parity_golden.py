#!/usr/bin/env python3
"""Writes the FreeType parity goldens of tests/font/raster with FreeType itself.

The golden of the ft_parity_golden test (tests/font/raster/ft_parity_golden.dats) is FreeType's
output, not the engine's: every glyph of the test's code points and sizes is rendered by
FreeType's unhinted grey path (FT_Set_Char_Size(px * 64, 0, 72, 72), FT_LOAD_RENDER |
FT_LOAD_NO_HINTING, FT_RENDER_MODE_NORMAL; the bold sections FT_GlyphSlot_Embolden before the
render) and printed in the harness's record format, then
digested like golden_check.py does (every 64th record verbatim, a SHA-256 per section). The test
holds the engine to these bytes; FreeType is needed only to regenerate them.

ft_synthetic_golden.golden holds the outlines of the faces the ft_synthetic_golden test builds: that
test writes them where its arguments say (ctest leaves them in the build directory), and their
paths, in the test's order, are the arguments after the root. Then only that golden is written.

Regenerate (FreeType 2.14.3, the version the engine follows):
  nix-shell -p "python3.withPackages(ps: [ps.freetype-py])" \
    --run "python3 -I tools/font/ft_parity_golden.py ."
  nix-shell -p "python3.withPackages(ps: [ps.freetype-py])" \
    --run "python3 -I tools/font/ft_parity_golden.py . build/ft_synthetic_compound.ttf \
      build/ft_synthetic_{cff,cff_slanted,cff_turned,cff_coarse,cid_joined,cid_slanted,cid_alone}.otf"
then check `python3 -c "import freetype; print(freetype.version())"` says (2, 14, 3).
"""

import os
import sys

import freetype

ROOT = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else ".")
sys.path.insert(0, os.path.join(ROOT, "tests", "support"))
import golden_check  # noqa: E402

FONTS = os.path.join(ROOT, "vendor", "fonts")
FACES = [
    ("plex_regular", "ibm-plex-mono/IBMPlexMono-Regular.ttf", "latin"),
    ("plex_semibold", "ibm-plex-mono/IBMPlexMono-SemiBold.ttf", "latin"),
    ("plex_light", "ibm-plex-mono/IBMPlexMono-Light.ttf", "latin"),
    ("plex_light_italic", "ibm-plex-mono/IBMPlexMono-LightItalic.ttf", "latin"),
    ("naskh", "notonaskh-arabic/NotoNaskhArabic-Regular.ttf", "arabic"),
]
SIZES = [10, 12, 14, 16, 18, 20, 24, 32, 48]
BOLD_SIZES = [12, 16, 24, 32]
SETS = {
    "latin": list(range(33, 127)) + [231, 287, 305, 246, 351, 252, 199, 286, 304, 214, 350, 220],
    "arabic": [1569] + list(range(1575, 1601)) + list(range(1601, 1611)) + list(range(1632, 1642)),
}
STRIDE = 64
GOLDEN = os.path.join(ROOT, "tests", "font", "raster", "ft_parity_golden.golden")
SYNTHETIC_FACES = ["compound", "cff", "cff_slanted", "cff_turned", "cff_coarse", "cid_joined",
                   "cid_slanted", "cid_alone"]
SYNTHETIC_SIZES = [12, 31, 48]
SYNTHETIC_GOLDEN = os.path.join(ROOT, "tests", "font", "raster", "ft_synthetic_golden.golden")


def record(face, cp, bold):
    gid = face.get_char_index(cp)
    if gid == 0:
        return None
    if bold:
        face.load_glyph(gid, freetype.FT_LOAD_NO_HINTING)
        freetype.raw.FT_GlyphSlot_Embolden(face.glyph._FT_GlyphSlot)
        face.glyph.render(freetype.FT_RENDER_MODE_NORMAL)
    else:
        face.load_glyph(gid, freetype.FT_LOAD_RENDER | freetype.FT_LOAD_NO_HINTING)
    slot = face.glyph
    bitmap = slot.bitmap
    if bitmap.width == 0 or bitmap.rows == 0:
        return f"gid={cp} adv={slot.advance.x} left=0 top=0 box=0x0 px"
    rows = []
    for y in range(bitmap.rows):
        row = bitmap.buffer[y * bitmap.pitch:y * bitmap.pitch + bitmap.width]
        rows.append(" |" + "".join(f" {v}" for v in row))
    return (f"gid={cp} adv={slot.advance.x} left={slot.bitmap_left} top={slot.bitmap_top} "
            f"box={bitmap.width}x{bitmap.rows} px" + "".join(rows))


def outline_record(face, gid):
    """A glyph by index: its advance and its outline at the size."""
    face.load_glyph(gid, freetype.FT_LOAD_NO_HINTING)
    slot = face.glyph
    ends = "".join(f" {end}" for end in slot.outline.contours)
    points = "".join(f" {x},{y},{tag & 3}"
                     for (x, y), tag in zip(slot.outline.points, slot.outline.tags))
    return f"gid={gid} adv={slot.advance.x} ends{ends} pts{points}"


def section(lines, face, title, px, charset, bold):
    face.set_char_size(px * 64, 0, 72, 72)
    lines.append(f"section {title}")
    for cp in SETS[charset]:
        line = record(face, cp, bold)
        if line is not None:
            lines.append(line)


def synthetic(paths):
    lines = []
    for name, path in zip(SYNTHETIC_FACES, paths, strict=True):
        face = freetype.Face(path)
        for px in SYNTHETIC_SIZES:
            face.set_char_size(px * 64, 0, 72, 72)
            lines.append(f"section {name}_{px}")
            lines.extend(outline_record(face, gid) for gid in range(face.num_glyphs))
    with open(SYNTHETIC_GOLDEN, "wb") as out:
        out.write(("\n".join(lines) + "\n").encode())
    print(f"event=ft_parity_golden freetype={freetype.version()} golden={SYNTHETIC_GOLDEN}")


def main():
    lines = []
    for name, path, charset in FACES:
        face = freetype.Face(os.path.join(FONTS, path))
        for px in SIZES:
            section(lines, face, f"{name}_{px}", px, charset, False)
        for px in BOLD_SIZES:
            section(lines, face, f"{name}_bold_{px}", px, charset, True)
    output = ("\n".join(lines) + "\n").encode()
    with open(GOLDEN, "wb") as out:
        out.write(golden_check.digest(output, STRIDE))
    print(f"event=ft_parity_golden freetype={freetype.version()} golden={GOLDEN}")


if __name__ == "__main__":
    if len(sys.argv) > 2:
        synthetic(sys.argv[2:])
    else:
        main()
