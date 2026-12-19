(* Private capability contract: Numeric operations shared by font modules. *)
staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"

fun bit(a: int, m: int):<1> int
fun iround(d: double):<1> int
(* Checked double -> int: NaN reads as 0, +-Inf and magnitudes past FONT_COORD_LIMIT clamp to +-FONT_COORD_LIMIT. *)
fun font_finite(d: double):<> double
(* num/den as a finite double; a zero or negative den (degenerate scale) reads as 0.0. *)
fun font_ratio(num: int, den: int):<1> double
(* Euclidean a mod m: the remainder is proven in [0, m). *)
fun font_mod{m:pos}(a: int, m: int(m)):<1> [r:nat | r < m] int(r)
