#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_work.sats"

(* A negative total marks a rejected table: the counts below are uint16 reads, so only the
   stored set count can be negative; it is logged and stops the sum instead of counting as zero. *)
fun rules{nb,n:nat} .<n>. (left: int(n), b: !BufN(nb), s: OtSpan, i: int, total: llint): llint =
    if left = 0 then
        total
    else let
        val child = gsub_ligature_rule_in(b, s, i)
    in
        rules(
            left - 1,
            b,
            s,
            iadd(i, 1),
            total + g0int2int_int_llint(gsub_ligature_rule_size_in(b, child) + 1)
        )
    end

fun rejected(): llint = let
    val () = println!("event=ligation_cost status=rejected reason=negative_count")
in
    ~1LL
end

fun sets{nb,n,m:nat | m <= nb} .<n>. (
    left: int(n),
    b: !BufN(nb),
    info: GsubLigatureInfoOf(m),
    i: int,
    total: llint
): llint =
    if left = 0 then
        total
    else let
        val child = gsub_ligature_set_in(b, info, i)
        val count = gsub_ligature_set_count_in(b, child)
        val value = rules(count, b, child.span, 0, total + g0int2int_int_llint(count + 1))
    in
        sets(left - 1, b, info, iadd(i, 1), value)
    end

(* The ligature payload validated the set count; the None case is a defensive visible reject. *)
fun cost_in{nb,m:nat | m <= nb}(b: !BufN(nb), info: GsubLigatureInfoOf(m)): llint = let
    val floor =
        g0int2int_int_llint(iadd(info.count, iadd(info.coverage.list, info.coverage.ranges)))
            + 1024LL
in
    case+ nat_ix(info.count) of
    | ~Some_vt(n) => sets(n, b, info, 0, floor)
    | ~None_vt() => rejected()
end

implement ot_ligation_charge{nb,m}(b, info, remaining) = let
    val cost = cost_in(b, info)
in
    if cost < g0int2int_int_llint(0) then
        false
    else if cost > g0int2int_int_llint(remaining) then
        false
    else let
        val () = remaining := isub(remaining, airlock_i32(cost))
    in
        true
    end
end
