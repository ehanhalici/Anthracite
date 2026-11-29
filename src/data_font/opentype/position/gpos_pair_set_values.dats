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

fun fill{bn,so,sl,n,i:nat | so + sl <= bn; i <= n}{r:nat} .<r>. (
    remaining: int(r),
    b: !BufN(bn),
    sp: OtSpanAt(so, sl),
    set: GposPairSet,
    f: GposPairFormat,
    cache: OtValueCache(n, i)
): GposPairPartial(n) = let
    val filled = ot_value_cache_filled(cache)
    and capacity = ot_value_cache_count(cache)
    val index = isub(filled, set.start)
    val first = ieq(imod(index, 2), 0)
    val format = if first then f.first else f.second
    val at =
        iadd(iadd(4, imul(idiv(index, 2), iadd(2, f.stride))), if first then 0 else f.first.size)
in
    if remaining = 0 then
        PairValuesPartial(cache)
    else if filled = capacity then let
        val () = ot_value_cache_dispose(cache)
    in
        PairValuesRejected(ot_error(OtReference(), set.span))
    end else
        case+ ot_value_parse_n(b, sp, at, format, set.floor) of
        | ~ValueRejected(e) => let
                val () = ot_value_cache_dispose(cache)
            in
                PairValuesRejected(e)
            end
        | ~ValueAccepted(v) => fill(remaining - 1, b, sp, set, f, ot_value_cache_append(cache, v))
end

(* The stored set span is bound to the image once per set. *)
fun bound{bn,n,i:nat | i <= n}{r:nat}(
    remaining: int(r),
    b: !BufN(bn),
    set: GposPairSet,
    f: GposPairFormat,
    cache: OtValueCache(n, i)
): GposPairPartial(n) = let
    val sp = ot_span_lift(set.span)
in
    if ot_span_in(bufn_len(b), sp) then
        fill(remaining, b, sp, set, f, cache)
    else let
        val () = ot_value_cache_dispose(cache)
    in
        PairValuesRejected(ot_error(OtBounds(), set.span))
    end
end

(* Per set: no allocation. set.count was validated by ot_rows_fit when the set was read, so a negative
   row count never arrives from a validated table; it is still rejected visibly, never clamped. *)
implement gpos_pair_set_values{bn,n,i}(b, set, f, cache) = let
    val n = airlock_int(imul(set.count, 2))
in
    if n >= 0 then
        bound(n, b, set, f, cache)
    else let
        val () = println!("event=gpos_pair_set_values status=rejected reason=negative_count")
        val () = ot_value_cache_dispose(cache)
    in
        PairValuesRejected(ot_error(OtBounds(), set.span))
    end
end
