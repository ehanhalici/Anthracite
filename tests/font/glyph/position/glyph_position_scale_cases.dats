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
staload "data_font/glyph/position/glyph_position_anchor.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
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
    | PositionDevice() => 1
    | PositionContextSet() => 1
    | PositionContextRule() => 1
    | PositionContextAction() => 1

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

fun outside(status: GlyphPositionStatus): bool =
    case+ status of
    | PositionDevice() => true
    | PositionContextSet() => true
    | PositionContextRule() => true
    | PositionContextAction() => true
    | PositionReady() => false
    | PositionDomain() => false
    | PositionReference() => false
    | PositionCapacity() => false
    | PositionOverflow() => false
    | PositionVariation() => false

(* A device table whose words the image does not hold refuses the value and the anchor that use it, by its
   own status; a size outside the table's range adds nothing. *)
fun devices(): Nat = let
    val none = ot_adjustment_absent()
    val device: OtDeviceInfo = @{
        span = @{offset = 0, length = 12},
        packing = OtBits8(),
        first = 16,
        last = 20
    }
    val adjusted: OtAdjustment = @{kind = AdjustmentDevice(), device = device, outer = 0, inner = 0}
    val zero = ot_value_zero()
    val value: OtValueInfo = @{
        units = zero.units,
        xPlace = none,
        yPlace = none,
        xAdvance = adjusted,
        yAdvance = none
    }
    val at_zero: OtAnchorInfo = @{
        kind = AnchorCoordinates(),
        x = 0,
        y = 0,
        point = 0,
        dx = none,
        dy = none
    }
    val anchor: OtAnchorInfo = @{
        kind = AnchorDevices(),
        x = 0,
        y = 0,
        point = 0,
        dx = adjusted,
        dy = none
    }
    val old: GlyphPosition = @{
        xAdvance = 0,
        yAdvance = 0,
        xOffset = 0,
        yOffset = 0,
        attachment = AttachmentNone(),
        parent = ~1,
        anchorX = 0,
        anchorY = 0
    }
    val inside: GlyphScaleIn = @{units = 1024, xPpem = 16, yPpem = 16}
    val past: GlyphScaleIn = @{units = 1024, xPpem = 21, yPpem = 21}
    val short = buf_make(8)
    val () = buf_index_borrow(short)
    val v = glyph_position_value(short, inside, value, old)
    val w = glyph_position_value(short, past, value, old)
    val mark = glyph_position_anchor_delta(short, inside, anchor, at_zero)
    val target = glyph_position_anchor_delta(short, inside, at_zero, anchor)
    val () = buf_unindex_borrow(short)
    val () = buf_free(short)
in
    test_miss(outside(v.status))
        + test_miss(glyph_position_ready(w.status))
        + test_miss(outside(mark.status))
        + test_miss(outside(target.status))
end

implement position_test_scale_cases() =
    sample(1024, 16, 10, 0, 10)
        + sample(1000, 16, 275, 0, 282)
        + sample(1024, 16, 10, 2, 138)
        + sample(2048, 16, 1, 0, 1)
        + sample(2048, 16, ~1, 0, ~1)
        + range()
        + devices()
