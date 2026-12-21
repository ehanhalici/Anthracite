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
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_shared.sats"
staload "data_font/opentype/position/gpos_mark_shared_work.sats"

(* The records i .. i+r-1 of the array: each one's class word is inside the array (its type). *)
fun rows{n,o,l,i,r:nat | o + l <= n; o + l <= SZ_MAX; 2 + 4 * (i + r) <= l; i + r <= 65535} .<r>. (
    r: int(r),
    b: !BufN(n),
    s: OtSpanAt(o, l),
    classes: natLte(65535),
    index: int(i)
):<1> bool =
    if r = 0 then
        true
    else if ot_u16_at(b, s, 2 + 4 * index) >= classes then
        false
    else
        rows(r - 1, b, s, classes, index + 1)

implement gpos_mark_records{n,o,l,c}(b, s, count, classes) = rows(count, b, s, classes, 0)
