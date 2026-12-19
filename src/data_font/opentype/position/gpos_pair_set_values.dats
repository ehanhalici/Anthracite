#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pair_work.sats"

fn reject_bounds{n,i:nat | i <= n}{so,sl:int}(
    sp: OtSpanAt(so, sl),
    cache: OtValueCache(n, i)
):<1> GposPairPartial(n) = let
    val () = ot_value_cache_dispose(cache)
in
    PairValuesRejected(ot_error(OtBounds(), sp))
end

fn reject_reference{n,i:nat | i <= n}(
    set: GposPairSet,
    cache: OtValueCache(n, i)
):<1> GposPairPartial(n) = let
    val () = ot_value_cache_dispose(cache)
in
    PairValuesRejected(ot_error(OtReference(), set.span))
end

fn reject_value{n,i:nat | i <= n}(
    e: OtError,
    cache: OtValueCache(n, i)
):<1> GposPairPartial(n) = let
    val () = ot_value_cache_dispose(cache)
in
    PairValuesRejected(e)
end

(* The values of a set, two for each record: the first value of a record is at the running offset,
   the second follows it, and the next record's first value follows a glyph word after that. Each
   value is parsed after the test that it ends at or before the floor (the parse itself has no
   bounds test) and the floor lies inside the set; the offset is at most the floor, or the glyph
   word after the last record (a record that is not read). A value that does not fit is the bounds
   error of the set, a cache with no room the reference error. One record is one step of the one
   self-recursion, so that the walk of a set is a loop. *)
fun records
    {bn,so,sl,x,y,a,fl,n,i,r:nat |
        so + sl <= bn;
        so + sl <= SZ_MAX;
        i <= n;
        a <= fl + 4;
        x <= 16;
        y <= 16
    }
    .<r>.
(
    remaining: int(r),
    b: !BufN(bn),
    sp: OtSpanAt(so, sl),
    set: GposPairSet,
    f1: OtValueFormatOf(x),
    f2: OtValueFormatOf(y),
    at: int(a),
    floor: int(fl),
    cache: OtValueCache(n, i)
):<1> GposPairPartial(n) =
    if remaining = 0 then
        PairValuesPartial(cache)
    else if ot_value_cache_filled(cache) = ot_value_cache_count(cache) then
        reject_reference(set, cache)
    else if floor > sp.length then
        reject_bounds(sp, cache)
    else if f1.size > floor - at then
        reject_bounds(sp, cache)
    else
        case+ ot_value_parse_at(b, sp, at, f1, floor) of
        | ~ValueRejected(e) => reject_value(e, cache)
        | ~ValueAccepted(v) => let
                val next = at + f1.size
                val cache2 = ot_value_cache_append(cache, v)
            in
                if ot_value_cache_filled(cache2) = ot_value_cache_count(cache2) then
                    reject_reference(set, cache2)
                else if f2.size > floor - next then
                    reject_bounds(sp, cache2)
                else
                    case+ ot_value_parse_at(b, sp, next, f2, floor) of
                    | ~ValueRejected(e) => reject_value(e, cache2)
                    | ~ValueAccepted(w) => records(
                            remaining - 1,
                            b,
                            sp,
                            set,
                            f1,
                            f2,
                            (next + f2.size) + 2,
                            floor,
                            ot_value_cache_append(cache2, w)
                        )
            end

(* The stored set span is bound to the image once per set. *)
fn bound{bn,x,y,n,i:nat | i <= n; x <= 16; y <= 16}(
    b: !BufN(bn),
    set: GposPairSet,
    f1: OtValueFormatOf(x),
    f2: OtValueFormatOf(y),
    cache: OtValueCache(n, i)
):<1> GposPairPartial(n) = let
    val image = bufn_capacity(b)
    val sp = ot_span_lift(set.span)
in
    if ot_span_in(bufn_len(b), sp) then
        records(set.count, b, sp, set, f1, f2, 4, set.floor, cache)
    else let
        val () = ot_value_cache_dispose(cache)
    in
        PairValuesRejected(ot_error(OtBounds(), set.span))
    end
end

(* Per set: no allocation. *)
implement gpos_pair_set_values{bn,n,i}(b, set, f, cache) = bound(b, set, f.first, f.second, cache)
