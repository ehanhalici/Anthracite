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

implement ot_adjustment_absent() =
    @{
        kind = AdjustmentAbsent(),
        device = @{span = @{offset = 0, length = 0}, packing = OtBits2(), first = 0, last = 0},
        outer = 0,
        inner = 0
    }

fn child{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
):<1> OtAdjustmentRead =
    case+ ot_device_parse_n(b, s) of
    | ~DeviceRejected(e) => AdjustmentRejected(e)
    | ~DeviceAccepted(d) =>
        AdjustmentAccepted(@{kind = AdjustmentDevice(), device = d, outer = 0, inner = 0})
    | ~DeviceVariation(outer, inner) => let
            val none = ot_adjustment_absent()
        in
            AdjustmentAccepted(@{
                kind = AdjustmentVariation(),
                device = none.device,
                outer = outer,
                inner = inner
            })
        end

(* The floor lies inside the parent (its type); a child at 0 is absent, one outside the parent or
   below the floor is invalid. *)
implement ot_adjustment_parse_n{n,o,l,r,f}(b, parent, offset, floor) = let
    val target = ot_child_at{n,o,l}(parent, offset, floor)
in
    case+ target.kind of
    | ChildMissing() => AdjustmentAccepted(ot_adjustment_absent())
    | ChildInvalid() => AdjustmentRejected(ot_error(OtBounds(), parent))
    | ChildPresent() => child(b, target.span)
end
