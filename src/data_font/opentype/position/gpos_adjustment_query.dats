#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/tables/opentype_device.sats"

fn resolved(pixels: OtPixels):<> OtPixelSample =
    @{kind = PixelResolved(), pixels = pixels, outer = 0, inner = 0}

fn device_sample(read: OtDevicePixels):<> OtPixelSample =
    if read.held then
        resolved(read.pixels)
    else
        @{kind = PixelOutside(), pixels = 0, outer = 0, inner = 0}

fn variation(a: OtAdjustment):<> OtPixelSample =
    @{kind = PixelVariation(), pixels = 0, outer = a.outer, inner = a.inner}

implement ot_adjustment_sample_at(b, a, ppem) =
    case+ a.kind of
    | AdjustmentAbsent() => resolved(0)
    | AdjustmentDevice() => device_sample(ot_device_pixels_at(b, a.device, ppem))
    | AdjustmentVariation() => variation(a)

implement ot_adjustment_sample_n(b, a, ppem) =
    case+ a.kind of
    | AdjustmentAbsent() => resolved(0)
    | AdjustmentDevice() => device_sample(ot_device_pixels_at(b, a.device, ppem))
    | AdjustmentVariation() => variation(a)

implement ot_adjustment_sample{p}(b, a, ppem) = let
    val () = buf_index_borrow(b)
    val r = ot_adjustment_sample_at(b, a, ppem)
    val () = buf_unindex_borrow(b)
in
    r
end

implement ot_value_sample{p}(b, v, ppem) =
    @{
        units = v.units,
        xPlace = ot_adjustment_sample(b, v.xPlace, ppem),
        yPlace = ot_adjustment_sample(b, v.yPlace, ppem),
        xAdvance = ot_adjustment_sample(b, v.xAdvance, ppem),
        yAdvance = ot_adjustment_sample(b, v.yAdvance, ppem)
    }

implement ot_value_zero() = let
    val a = ot_adjustment_absent()
in
    @{
        units = @{xPlace = 0, yPlace = 0, xAdvance = 0, yAdvance = 0},
        xPlace = a,
        yPlace = a,
        xAdvance = a,
        yAdvance = a
    }
end
