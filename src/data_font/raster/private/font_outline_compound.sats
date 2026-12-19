(* Private capability contract: Composing TrueType component outlines. *)
staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"

(* The outline of glyph gid (a glyph id read once where it enters, see raster_ttf). *)
fun load_ttf_outline{g:nat}(f: !Font, gid: int(g)):<1> void
