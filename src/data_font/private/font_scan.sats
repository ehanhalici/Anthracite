(* Private capability contract: Scanline coverage and supersample reduction. *)
staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"

(* A glyph box side: 2 .. 254 pixels. *)
typedef GlyphSide = [n:nat | n >= 2; n <= 254] int(n)

(* The side of the box of a glyph d pixels across: the rounded size, 2 more, held to 2 .. 254. *)
fun glyph_box_side(d: double):<1> GlyphSide
(* The box bw x bh at (x0, y0) lies inside the atlas: it is a fact of the call. *)
fun raster_scan_to_atlas{x,y,w,h:nat | w > 0; h > 0; x + w <= 1024; y + h <= 1024}(
    f: !Font,
    x0: int(x),
    y0: int(y),
    bw: int(w),
    bh: int(h)
):<1> void
