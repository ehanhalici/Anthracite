#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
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

implement font_mod(a, m) = let
    val a1 = airlock_int(a)
in
    if a1 >= 0 then
        mod_nat(a1, m)
    else let
        val r = mod_nat(~a1, m)
    in
        if r = 0 then 0 else arith_sub(m, r)
    end
end
