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
staload "data_font/opentype/position/gpos_value_work.sats"

(* A format that omits the field (offset below 0) contributes no font units: the value record has no
   such member. A field it includes lies inside the record (the format's type), which lies inside the
   parent (the caller's), so its two bytes are a proven read. *)
fn units{n,o,l,a,z:nat | o + l <= n; o + l <= SZ_MAX; a + z <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    at: int(a),
    field: OtFieldOffsetIn(z)
):<1> OtS16 =
    if field < 0 then
        0
    else
        ot_s16_at(b, s, at + field)

implement ot_value_units_at{n,o,l,a,z}(b, s, at, f) =
    @{
        xPlace = units{n,o,l,a,z}(b, s, at, f.xp),
        yPlace = units{n,o,l,a,z}(b, s, at, f.yp),
        xAdvance = units{n,o,l,a,z}(b, s, at, f.xa),
        yAdvance = units{n,o,l,a,z}(b, s, at, f.ya)
    }

implement ot_value_device_at{n,o,l,a,z}(b, s, at, field) =
    if field < 0 then
        0
    else
        ot_u16_at(b, s, at + field)
