#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pair_work.sats"

(* Binary search over left candidates starting at lo: each probe discards at least the middle one,
   so the candidate count is the measure. The result is the found candidate (below the set count c)
   or ~1. The glyph word of a candidate is at 2 + candidate * (pair stride + 2): a product of a
   uint16 index and at most 34 bytes. A row outside the set (never a validated set) is logged and
   ends the search as a miss. *)
fun search
    {k,lo,c,nb,o,l,z:nat | lo + k <= c; c <= 65535; o + l <= nb; o + l <= SZ_MAX; z <= 32}
    .<k>.
(
    left: int(k),
    b: !BufN(nb),
    span: OtSpanAt(o, l),
    stride: int(z),
    glyph: natLte(65535),
    lo: int(lo),
    count: int(c)
):<1> [i:int | ~1 <= i; i < c] int(i) =
    if left = 0 then
        ~1
    else let
        val half = left / 2
        val mid = lo + half
        val (pf | row) = arith_mul_bounded{65535,34}(mid, stride + 2)
        prval () = mul_nat_nat_nat(pf)
        val at = 2 + row
    in
        if at + 2 > span.length then let
            val () = println!("event=gpos_pair_query status=rejected reason=row_outside_set")
        in
            ~1
        end else let
            val value = ot_u16_at(b, span, at)
        in
            if value = glyph then
                mid
            else if value < glyph then
                search(left - half - 1, b, span, stride, glyph, mid + 1, count)
            else
                search(half, b, span, stride, glyph, lo, count)
        end
    end

implement gpos_pair_search{k,lo,c,nb,o,l,z}(left, b, span, stride, glyph, lo, count) =
    search(left, b, span, stride, glyph, lo, count)
