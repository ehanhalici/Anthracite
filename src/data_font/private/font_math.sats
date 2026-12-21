(* Private capability contract: Numeric operations shared by font modules. *)
staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"

(* Checked double -> int: NaN reads as 0, +-Inf and magnitudes past FONT_COORD_LIMIT clamp to +-FONT_COORD_LIMIT. *)
fun font_finite(d: double):<> double
(* num/den as a finite double; a zero den (degenerate scale) reads as 0.0. *)
fun font_ratio(num: Nat, den: Nat):<1> double
