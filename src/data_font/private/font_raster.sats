(* Private capability contract: TrueType glyph rasterization orchestration. *)
staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"

(* The regular glyph gid of the installed face (the character path of font_glyph). *)
fun raster_ttf(f: !Font, r: !Rend, gid: Nat, g: &gmet >> _): void
(* Glyph gid at the given weight: a strong glyph's outline is emboldened before it is scanned. *)
fun raster_glyph(f: !Font, r: !Rend, weight: TextWeight, gid: Nat, g: &gmet >> _): void
