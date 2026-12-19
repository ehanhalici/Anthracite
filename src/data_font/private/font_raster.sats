(* Private capability contract: TrueType glyph rasterization orchestration. *)
staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"

(* The regular glyph gid of the installed face (the character path of font_glyph). *)
fun raster_ttf(f: !Font, r: !Rend, gid: Nat, g: &gmet >> _):<1> void

(* How the installed face's outline is drawn: as the face has it, or grown outward by the stroke
   of synthetic emboldening (a strong glyph of a face with no strong face of its own). *)
datatype OutlineDraw =
      OutlineAsIs
    | OutlineEmboldened

(* Glyph gid of the installed face, drawn so: an emboldened outline is grown before it is
   scanned. *)
fun raster_glyph(f: !Font, r: !Rend, draw: OutlineDraw, gid: Nat, g: &gmet >> _):<1> void
