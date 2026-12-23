#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "font/glyph/position/glyph_position_contracts.sats"

fun sample(
    units: GlyphUnits,
    ppem: GlyphPpem,
    design: GlyphDesign,
    pixels: GlyphDevicePixels,
    want: int
): Nat = let
    val v = glyph_position_coordinate(units, ppem, design, pixels)
in
    if glyph_position_ready(v.status) andalso ieq(v.value, want) then
        0
    else
        1
end

fun overflowed(c: GlyphCoordinate): Nat =
    case+ c.status of
    | PositionOverflow() => 0
    | PositionReady() => 1
    | PositionDomain() => 1
    | PositionReference() => 1
    | PositionCapacity() => 1
    | PositionVariation() => 1

fun held(c: GlyphCoordinate, want: int): Nat =
    test_miss(glyph_position_ready(c.status) andalso ieq(c.value, want))

(* Both ends of the coordinate range are ready, one past either is the overflow. *)
fun range(): Nat = let
    macdef MAX = GLYPH_COORD_MAX_VALUE
in
    held(glyph_position_sum(MAX - 1, 1), MAX)
        + held(glyph_position_difference(1 - MAX, 1), ~MAX)
        + overflowed(glyph_position_sum(MAX, 1))
        + overflowed(glyph_position_difference(~MAX, 1))
end

implement position_test_scale_cases() =
    sample(1024, 16, 10, 0, 10)
        + sample(1000, 16, 275, 0, 282)
        + sample(1024, 16, 10, 2, 138)
        + sample(2048, 16, 1, 0, 1)
        + sample(2048, 16, ~1, 0, ~1)
        + range()
