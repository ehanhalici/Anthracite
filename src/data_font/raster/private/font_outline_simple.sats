(* Private capability contract: Decoding simple TrueType contours. *)
staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_font/raster/font_gray.sats"

(* A simple glyph of l >= 10 bytes at o of an image of n bytes (its header read: ncont contours),
   its points written in 26.6 pixels at scale (FT_MulFix of each coordinate, TT_Process_Simple_Glyph):
   every read of its flags, end points and coordinates is a proven offset inside the glyph. A glyph
   that is truncated, asks for more contours than the end table holds or more points than the
   limit is rejected with a report (font_report) and adds nothing (the counts stay). *)
fun decode_simple{n,o,l,c:nat | 10 <= l; o + l <= n; 1 <= c; c <= 32767}(
    f: !Font,
    n: int(n),
    o: int(o),
    l: int(l),
    ncont: int(c),
    scale: FtScale
):<1> void
