#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_shared.sats"
staload "data_font/opentype/position/gpos_mark_shared_work.sats"

fun rows{bn,o,l,n:nat | o + l <= bn} .<n>. (
    n: int(n),
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    classes: int,
    index: int
): bool =
    if n = 0 then
        true
    else let
        val w = ot_u16_row(b, s, iadd(2, imul(index, 4)))
    in
        if not(w.ok) then
            false
        else if ige(w.value, classes) then
            false
        else
            rows(n - 1, b, s, classes, iadd(index, 1))
    end

(* Validated by ot_rows_fit at the caller; a negative count is rejected visibly, never clamped. *)
implement gpos_mark_records{bn,o,l}(b, s, count, classes) = let
    val n = airlock_int(count)
in
    if n >= 0 then
        rows(n, b, s, classes, 0)
    else let
        val () = println!("event=gpos_mark_records status=rejected reason=negative_count")
    in
        false
    end
end
