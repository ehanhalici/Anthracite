#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pair_work.sats"

(* The glyph word of record i of the c records of a set, at 2 + i * width: a product of a uint16 index
   and at most 34 bytes. The set holds its records: c * w = i * w + (c - i - 1) * w + w. *)
fn glyph_word
    {i,c,nb,o,l,w:nat |
        i < c;
        c <= 65535;
        o + l <= nb;
        o + l <= SZ_MAX;
        2 <= w;
        w <= 34;
        2 + c * w <= l
    }
(
    b: !BufN(nb),
    span: OtSpanAt(o, l),
    width: int(w),
    index: int(i),
    count: int(c)
):<1> natLte(65535) = let
    val (pf | row) = arith_mul_bounded{65535,34}(index, width)
    prval () = mul_nat_nat_nat(pf)
    prval rest = mul_make{c - i - 1,w}()
    prval () = mul_nat_nat_nat(rest)
    prval () = mul_elim(mul_add_const{1}(mul_distribute2(pf, rest)))
in
    ot_u16_at(b, span, 2 + row)
end

(* Binary search over left candidates starting at lo: each probe discards at least the middle one,
   so the candidate count is the measure. The result is the found candidate (below the set count c)
   or ~1. *)
fun search
    {k,lo,c,nb,o,l,w:nat |
        lo + k <= c;
        c <= 65535;
        o + l <= nb;
        o + l <= SZ_MAX;
        2 <= w;
        w <= 34;
        c == 0 || 2 + c * w <= l
    }
    .<k>.
(
    left: int(k),
    b: !BufN(nb),
    span: OtSpanAt(o, l),
    width: int(w),
    glyph: natLte(65535),
    lo: int(lo),
    count: int(c)
):<1> [i:int | ~1 <= i; i < c] int(i) =
    if left = 0 then
        ~1
    else let
        val half = left / 2
        val mid = lo + half
        val value = glyph_word(b, span, width, mid, count)
    in
        if value = glyph then
            mid
        else if value < glyph then
            search(left - half - 1, b, span, width, glyph, mid + 1, count)
        else
            search(half, b, span, width, glyph, lo, count)
    end

implement gpos_pair_search{k,lo,c,nb,o,l,w}(left, b, span, width, glyph, lo, count) =
    search(left, b, span, width, glyph, lo, count)
