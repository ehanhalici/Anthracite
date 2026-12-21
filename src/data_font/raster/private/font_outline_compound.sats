(* Private capability contract: Composing TrueType component outlines. *)
staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_font/raster/font_gray.sats"

(* The outline of glyph gid (a glyph id read once where it enters, see raster_ttf) at a scale, as
   FreeType's unhinted TrueType loader leaves it (ttgload.c): points in 26.6 pixels, components
   transformed and moved, the left phantom point on the origin; the advance is pp2.x - pp1.x. *)
fun load_ttf_outline{g:nat}(f: !Font, gid: int(g), scale: FtScale):<1> Advance26
