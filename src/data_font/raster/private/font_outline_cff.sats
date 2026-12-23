(* Private capability contract: Decoding Type 2 CFF glyph outlines. *)
staload "mem.sats"
staload "foundation/work_tally.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_font/raster/font_gray.sats"

(* The outline of glyph gid decoded in font units and taken to the size: each coordinate
   FT_MulFix(v, scale) (65536 keeps font units); the advance is the hmtx advance scaled the same
   way. *)
fun load_cff_outline{g:nat}(f: !Font, gid: int(g), scale: FtScale):<1> Advance26

(* Leaves the glyph empty and reports why it has no outline (font_report). *)
fun cff_outline_refused(f: !Font, why: CffRefusal):<1> void
