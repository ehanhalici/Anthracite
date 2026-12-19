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

fn reject_bounds{m,c,i:nat | i <= c}{o,l:int}(
    sp: OtSpanAt(o, l),
    cache: OtValueCache(c, i)
):<1> GposPairBoundRead(m) = let
    val () = ot_value_cache_dispose(cache)
in
    PairBoundRejected(ot_error(OtBounds(), sp))
end

(* The records follow each other from byte 16: the offset of a value is the end of the one before
   it, and a value that ends past the floor is the bounds error of the parse that would read it.
   Each record is the two values of a cell of the matrix, so the cache of 2q rows holds 2k of them
   before cell k: the cache is full exactly after the last cell, and the room for both values of a
   cell is a fact of the types. One cell is one step of the one self-recursion (a loop). *)
fun cells
    {bn,m,o,l,x,y,a,fl,q,k:nat |
        m <= bn;
        o + l <= bn;
        o + l <= SZ_MAX;
        a <= fl;
        fl <= l;
        k <= q;
        2 * q <= SZ_MAX;
        x <= 16;
        y <= 16
    }
    .<q-k>.
(
    b: !BufN(bn),
    sp: OtSpanAt(o, l),
    info: GposPairInfo(m),
    f1: OtValueFormatOf(x),
    f2: OtValueFormatOf(y),
    at: int(a),
    floor: int(fl),
    cache: OtValueCache(2 * q, 2 * k)
):<1> GposPairBoundRead(m) =
    if ot_value_cache_filled(cache) = ot_value_cache_count(cache) then
        PairBoundAccepted(PairClassesAt(info, cache))
    else if f1.size > floor - at then
        reject_bounds(sp, cache)
    else
        case+ ot_value_parse_at(b, sp, at, f1, floor) of
        | ~ValueRejected(e) => let
                val () = ot_value_cache_dispose(cache)
            in
                PairBoundRejected(e)
            end
        | ~ValueAccepted(v) => let
                val next = at + f1.size
                val cache2 = ot_value_cache_append(cache, v)
            in
                if f2.size > floor - next then
                    reject_bounds(sp, cache2)
                else
                    case+ ot_value_parse_at(b, sp, next, f2, floor) of
                    | ~ValueRejected(e) => let
                            val () = ot_value_cache_dispose(cache2)
                        in
                            PairBoundRejected(e)
                        end
                    | ~ValueAccepted(w) => cells{bn,m,o,l,x,y,a + x + y,fl,q,k + 1}(
                            b,
                            sp,
                            info,
                            f1,
                            f2,
                            next + f2.size,
                            floor,
                            ot_value_cache_append(cache2, w)
                        )
            end

(* A format of no bytes has no cache: every cell reads as zero values. The cells are two values
   each; the work budget limits the cache. *)
implement gpos_pair_matrix{bn,m,o,l,x,y,q,fl}(b, s, info, f, cells_count, floor) =
    if f.stride = 0 then
        PairBoundAccepted(PairNoOpClassesAt(info))
    else let
        val count = 2 * cells_count
    in
        if not(ot_value_cache_capacity(count)) then
            PairBoundRejected(ot_error(OtCapacity(), info.span))
        else
            cells{bn,m,o,l,x,y,16,fl,q,0}(
                b,
                s,
                info,
                f.first,
                f.second,
                16,
                floor,
                ot_value_cache_make(count)
            )
    end
