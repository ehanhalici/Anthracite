#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "flag.sats"
staload "os/cstr.sats"
staload "core_render/gl.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"

(* Numeric operations shared by font modules. *)
staload "data_font/private/font_math.sats"

implement bit(a, m) = anth_bit(a, m)

(* Coordinates stay below 2^29 so sums and differences of two of them cannot overflow an int. *)
macdef FONT_COORD_LIMIT = 536870911.0

implement font_finite(d) =
    if d >= 0.0 then (
        if d >= FONT_COORD_LIMIT then
            FONT_COORD_LIMIT
        else
            d
    ) else if d < 0.0 then (
        if d <= ~FONT_COORD_LIMIT then
            ~FONT_COORD_LIMIT
        else
            d
    ) else
        0.0

implement font_ratio(num, den) =
    if den <= 0 then
        0.0
    else
        font_finite(n_i2d(num) / n_i2d(den))

(* The one place a coordinate leaves the double domain: the clamped value rounded half away from
   zero. The negative half rounds the magnitude and negates it as a double, so the int conversion
   sees the same integral value as before and no int negation is left. *)
implement iround(d) = let
    val c = font_finite(d)
in
    if c >= 0.0 then
        n_d2i(n_floor(c + 0.5))
    else
        n_d2i(0.0 - n_floor((0.0 - c) + 0.5))
end

fn mod_nat{m:pos}{a:nat}(a: int(a), m: int(m)):<> [r:nat | r < m] int(r) = arith_nmod(a, m)

(* The remainder of a modulo m, never negative. A negative a is -(q) with q = (-a - 1) + 1: with
   t = (-a - 1) mod m, the remainder of -a is t + 1 (0 when that is m), so the result m - (t + 1) is
   m - 1 - t in both cases, and no negation of an int's lowest value is formed. *)
implement font_mod(a, m) = let
    val a1: I32 = int_of_llint(llint_of_any_int(a))
in
    if a1 >= 0 then
        mod_nat(a1, m)
    else
        arith_sub(arith_sub(m, 1), mod_nat(arith_neg(arith_add(a1, 1)), m))
end
