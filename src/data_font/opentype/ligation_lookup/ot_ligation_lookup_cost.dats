#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_work.sats"

(* The cost of a ligature subtable is charged against the work budget a piece at a time: each piece
   is a uint16 count plus one, so it is a proven int, and a budget that a piece exceeds answers false
   at that piece. The sum of all pieces is the cost, but it is never formed (it can pass an int). *)
fun rules{nb,n,i:nat | i + n <= 65535} .<n>. (
    left: int(n),
    b: !BufN(nb),
    s: OtSpan,
    i: int(i),
    budget: &WorkLeft >> WorkLeft
):<1> bool =
    if left = 0 then
        true
    else let
        val child = gsub_ligature_rule_in(b, s, i)
        val size = gsub_ligature_rule_size_in(b, child)
    in
        if ot_layout_charge(budget, size + 1) then
            rules(left - 1, b, s, i + 1, budget)
        else
            false
    end

fun sets{nb,n,i,m,c:nat | m <= nb; i + n == c} .<n>. (
    left: int(n),
    b: !BufN(nb),
    info: GsubLigatureInfoAt(m, c),
    i: int(i),
    budget: &WorkLeft >> WorkLeft
):<1> bool =
    if left = 0 then
        true
    else let
        val child = gsub_ligature_set_at(b, info, i)
        val count = gsub_ligature_set_count_in(b, child)
    in
        if not(ot_layout_charge(budget, count + 1)) then
            false
        else if rules(count, b, child.span, 0, budget) then
            sets(left - 1, b, info, i + 1, budget)
        else
            false
    end

(* The subtable's own bytes: its set offsets and its coverage rows, plus a fixed overhead. Every one
   of them lies inside the image, which is at most SZ_MAX bytes, so their sum fits an int. *)
fn cost_in{nb,m:nat | m <= nb; nb <= SZ_MAX}(
    b: !BufN(nb),
    info: GsubLigatureInfoOf(m),
    budget: &WorkLeft >> WorkLeft
):<1> bool = let
    val coverage = info.coverage
    val floor = info.count + (coverage.list + coverage.ranges) + 1024
in
    if ot_layout_charge(budget, floor) then
        sets(info.count, b, info, 0, budget)
    else
        false
end

(* A cost the remaining budget cannot pay leaves the budget as it was. *)
implement ot_ligation_charge{nb,m}(b, info, remaining) = let
    val capacity = bufn_capacity(b)
    var left: WorkLeft = remaining
    val paid = cost_in(b, info, left)
in
    if paid then let
        val () = remaining := left
    in
        true
    end else
        false
end
