#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
#include "foundation/quotient.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_work.sats"

(* A design value times a ppem times 64: at most 2^31 * 65535 * 64 either way, below 2^47. *)
stadef SCALED_MAX = 2147483648 * 65535 * 64

implement glyph_position_ready(status) =
    case+ status of
    | PositionReady() => true
    | PositionDomain() => false
    | PositionReference() => false
    | PositionCapacity() => false
    | PositionOverflow() => false
    | PositionVariation() => false

(* A 64-bit coordinate held to the int range: past either end is the overflow status. The bound
   names the int range; the narrowing inside it is proven (int_of_llint). *)
implement glyph_position_checked{v}(value) =
    if value < llint_sub(0LL, 2147483648LL) then
        @{status = PositionOverflow(), value = 0}
    else if value > 2147483647LL then
        @{status = PositionOverflow(), value = 0}
    else
        @{status = PositionReady(), value = int_of_llint(value)}

implement glyph_position_sum(a, b) =
    glyph_position_checked(llint_add(llint_of_any_int(a), llint_of_any_int(b)))

implement glyph_position_difference(a, b) =
    glyph_position_checked(llint_sub(llint_of_any_int(a), llint_of_any_int(b)))

implement glyph_position_negated(a) = glyph_position_checked(llint_sub(0LL, llint_of_any_int(a)))

(* value / units rounded half away from zero, as C divides the shifted magnitude: |value| stays
   below 2^47, so every step is a proven 64-bit operation. *)
fn rounded{v,u:int | ~SCALED_MAX <= v; v <= SCALED_MAX; 16 <= u; u <= 16384}(
    value: llint(v),
    units: llint(u)
):<> [r:int | ~(SCALED_MAX + 8192) <= r; r <= SCALED_MAX + 8192] llint(r) = let
    val half = llint_ndiv(units, 2LL)
    prval () = quotient_le{u,2}()
in
    if value >= 0LL then let
        prval () = quotient_le{v + ndiv(u,2),u}()
    in
        llint_ndiv(llint_add(value, half), units)
    end else let
        val up = llint_add(llint_sub(0LL, value), half)
        prval () = quotient_le{~v + ndiv(u,2),u}()
    in
        llint_sub(0LL, llint_ndiv(up, units))
    end
end

fn scaled{u,q:int | 16 <= u; u <= 16384; 1 <= q; q <= 65535}(
    units: llint(u),
    ppem: llint(q),
    design: int,
    pixels: int
):<1> GlyphCoordinate = let
    val [d:int] d = llint_of_any_int(design)
    prval pf = mul_make{d,q}()
    prval () = arith_mul_bound_lemma{2147483648,65535}(pf)
    val numerator = llint_mul(llint_mul(d, ppem), 64LL)
    val device = llint_mul(llint_of_any_int(pixels), 64LL)
in
    glyph_position_checked(llint_add(rounded(numerator, units), device))
end

implement glyph_position_coordinate(units, ppem, design, pixels) = let
    val u = llint_of_any_int(units)
    and p = llint_of_any_int(ppem)
in
    if u < 16LL then
        @{status = PositionDomain(), value = 0}
    else if u > 16384LL then
        @{status = PositionDomain(), value = 0}
    else if p < 1LL then
        @{status = PositionDomain(), value = 0}
    else if p > 65535LL then
        @{status = PositionDomain(), value = 0}
    else
        scaled(u, p, design, pixels)
end
