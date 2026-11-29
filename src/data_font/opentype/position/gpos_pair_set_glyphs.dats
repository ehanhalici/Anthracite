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
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pair_work.sats"

fun rows{bn,o,l,n:nat | o + l <= bn} .<n>. (
    n: int(n),
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    stride: int,
    glyphs: int,
    i: int,
    previous: int
): bool =
    if n = 0 then
        true
    else let
        val w = ot_u16_row(b, s, iadd(2, imul(i, stride)))
        val gid = w.value
    in
        if not(w.ok) then
            false
        else if ile(gid, previous) orelse ige(gid, glyphs) then
            false
        else
            rows(n - 1, b, s, stride, glyphs, iadd(i, 1), gid)
    end

(* Per set: no allocation. The caller checked ot_rows_fit for this count, so a negative count never
   arrives from a validated table; it is still rejected visibly (false), never clamped. *)
implement gpos_pair_set_glyphs{bn,o,l}(b, s, count, stride, glyphs) = let
    val n = airlock_int(count)
in
    if n >= 0 then
        rows(n, b, s, stride, glyphs, 0, ~1)
    else let
        val () = println!("event=gpos_pair_set_glyphs status=rejected reason=negative_count")
    in
        false
    end
end
