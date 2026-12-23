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
   is a uint16 count plus one, so it is a proven int, and a budget that a piece exceeds is unpaid
   at that piece. The sum of all pieces is the cost, but it is never formed (it can pass an int). *)
fun rules{nb,o,l,c,n:nat | o + l <= nb; o + l <= SZ_MAX; c <= 65535; 2 + 2 * c <= l; n <= c} .<n>. (
    left: int(n),
    b: !BufN(nb),
    set: OtSpanAt(o, l),
    count: int(c),
    budget: &WorkLeft >> WorkLeft
):<1> OtLigationCharge =
    if left = 0 then
        LigationPaid()
    else let
        val child = gsub_ligature_rule_at(b, set, count, count - left)
        val rule = gsub_ligature_rule_open(b, child.span)
    in
        if not(rule.held) then
            LigationUnread()
        else if ot_layout_charge(budget, rule.size + 1) then
            rules(left - 1, b, set, count, budget)
        else
            LigationUnpaid()
    end

fun sets{nb,n,i,m,c:nat | m <= nb; i + n == c} .<n>. (
    left: int(n),
    b: !BufN(nb),
    info: GsubLigatureInfoAt(m, c),
    i: int(i),
    budget: &WorkLeft >> WorkLeft
):<1> OtLigationCharge =
    if left = 0 then
        LigationPaid()
    else let
        val set = gsub_ligature_set_open(b, gsub_ligature_set_at(b, info, i))
        val count = set.count
    in
        if not(set.held) then
            LigationUnread()
        else if not(ot_layout_charge(budget, count + 1)) then
            LigationUnpaid()
        else
            case+ rules(count, b, set.span, count, budget) of
            | LigationPaid() => sets(left - 1, b, info, i + 1, budget)
            | LigationUnpaid() => LigationUnpaid()
            | LigationUnread() => LigationUnread()
    end

(* The subtable's own bytes: its set offsets and its coverage rows, plus a fixed overhead. Every one
   of them lies inside the image, which is at most SZ_MAX bytes, so their sum fits an int. *)
fn cost_in{nb,m:nat | m <= nb; nb <= SZ_MAX}(
    b: !BufN(nb),
    info: GsubLigatureInfoOf(m),
    budget: &WorkLeft >> WorkLeft
):<1> OtLigationCharge = let
    val coverage = info.coverage
    val floor = info.count + (coverage.list + coverage.ranges) + 1024
in
    if ot_layout_charge(budget, floor) then
        sets(info.count, b, info, 0, budget)
    else
        LigationUnpaid()
end

(* A cost the remaining budget cannot pay leaves the budget as it was. *)
implement ot_ligation_charge{nb,m}(b, info, remaining) = let
    val capacity = bufn_capacity(b)
    var left: WorkLeft = remaining
    val charge = cost_in(b, info, left)
    val () =
        case+ charge of
        | LigationPaid() => remaining := left
        | LigationUnpaid() => ()
        | LigationUnread() => ()
in
    charge
end
