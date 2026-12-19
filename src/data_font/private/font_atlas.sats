(* Private capability contract: Atlas packing and texture upload orchestration. *)
staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"

(* The cell a glyph box of w x h pixels is packed at, with the 2-pixel margin to its right and below
   inside the atlas (x + w + 2 and y + h + 2 are at most the last pixel, FONT_ATLAS_SIDE - 1), and the
   height of the row it ends (at most the tallest box, 254). reset says the atlas was full: the
   packing restarts at the origin. *)
typedef FontAtlasSlotOf(w:int,h:int) = [x,y,r:nat |
    x + w + 2 <= 1023;
    y + h + 2 <= 1023;
    r <= 254
] @{
    x = int(x),
    y = int(y),
    row = int(r),
    reset = bool
}

fun font_atlas_plan{w,h:nat | w >= 2; w <= 254; h >= 2; h <= 254}(
    f: !Font,
    bw: int(w),
    bh: int(h)
):<1> FontAtlasSlotOf(w, h)
(* Packs a box of bw x bh pixels, flushing and clearing the atlas first when it is full; the slot is
   where the box goes. *)
fun reserve{w,h:nat | w >= 2; w <= 254; h >= 2; h <= 254}(
    f: !Font,
    r: !Rend,
    bw: int(w),
    bh: int(h)
):<1> FontAtlasSlotOf(w, h)
fun upload{x,y,w,h:nat | w > 0; h > 0; x + w <= 1024; y + h <= 1024}(
    f: !Font,
    r: !Rend,
    x: int(x),
    y: int(y),
    w: int(w),
    h: int(h)
):<1> void
