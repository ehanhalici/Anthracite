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
staload "data_font/opentype/position/gpos_pair_sets.sats"
staload "data_font/opentype/position/gpos_pair_work.sats"

(* One PairSet: its record count, then count records of a glyph word and the two values. The set
   ends at the floor of its records, inside the set; the rows it adds to the cache are two for each
   record: the total is within the rows the work budget holds (the capacity test of the sum). *)
fun append
    {bn,o,l,so,sl,n,i,x,y:nat |
        bn <= SZ_MAX;
        o + l <= bn;
        so + sl <= bn;
        2 <= sl;
        i < n;
        n <= 65535;
        10 + 2 * n <= l;
        x <= 16;
        y <= 16
    }
    .<n-i,0>.
(
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    set: OtSpanAt(so, sl),
    f: GposPairFormatOf(x, y),
    glyphs: OtGlyphCount,
    cache: GposPairSets(n, i),
    total: OtValueRows
):<1> GposPairSetRead(n) = let
    val count = ot_u16_at(b, set, 0)
    val stride = f.stride + 2
    val (pf | rows) = arith_mul_bounded{65535,34}(count, stride)
    prval () = mul_nat_nat_nat(pf)
    val next = total + 2 * count
    val floor = 2 + rows
in
    if floor > set.length then let
        val () = gpos_pair_sets_dispose(cache)
    in
        PairSetsRejected(ot_error(OtBounds(), set))
    end else if not(ot_value_cache_capacity(next)) then let
        val () = gpos_pair_sets_dispose(cache)
    in
        PairSetsRejected(ot_error(OtCapacity(), set))
    end else if not(gpos_pair_set_glyphs(b, set, count, stride, glyphs)) then let
        val () = gpos_pair_sets_dispose(cache)
    in
        PairSetsRejected(ot_error(OtOrder(), set))
    end else let
        val info: GposPairSet = @{span = set, count = count, start = total, floor = floor}
    in
        fill(b, s, f, glyphs, gpos_pair_sets_append(cache, info), next)
    end
end
and fill
    {bn,o,l,n,i,x,y:nat |
        bn <= SZ_MAX;
        o + l <= bn;
        i <= n;
        n <= 65535;
        10 + 2 * n <= l;
        x <= 16;
        y <= 16
    }
    .<n-i,1>.
(
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    f: GposPairFormatOf(x, y),
    glyphs: OtGlyphCount,
    cache: GposPairSets(n, i),
    total: OtValueRows
):<1> GposPairSetRead(n) = let
    val count = gpos_pair_sets_count(cache)
    and index = gpos_pair_sets_filled(cache)
in
    if index = count then
        PairSetsAccepted(cache, total)
    else let
        val child = ot_child_at{bn,o,l}(s, ot_u16_at(b, s, 10 + 2 * index), 10 + 2 * count)
    in
        case+ child.kind of
        | ChildMissing() => let
                val () = gpos_pair_sets_dispose(cache)
            in
                PairSetsRejected(ot_error(OtBounds(), s))
            end
        | ChildInvalid() => let
                val () = gpos_pair_sets_dispose(cache)
            in
                PairSetsRejected(ot_error(OtBounds(), s))
            end
        | ChildPresent() =>
            if child.span.length < 2 then let
                val () = gpos_pair_sets_dispose(cache)
            in
                PairSetsRejected(ot_error(OtBounds(), child.span))
            end else
                append(b, s, child.span, f, glyphs, cache, total)
    end
end

implement gpos_pair_sets_read{bn,o,l,n,x,y}(b, s, count, f, glyphs) = let
    val image = bufn_capacity(b) (* its type states bn <= SZ_MAX *)
in
    fill(b, s, f, glyphs, gpos_pair_sets_make(count), 0)
end
