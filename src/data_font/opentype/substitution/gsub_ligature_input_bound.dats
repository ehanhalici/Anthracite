#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_info.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"

(* One unit of the work budget per rule, as the match walk charges it; the recursion descends on the
   rule count (a uint16). *)
fun rules{nb,n,i:nat | i + n <= 65535} .<n>. (
    left: int(n),
    b: !BufN(nb),
    s: OtSpan,
    i: int(i),
    maximum: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
):<1> GsubLigatureInputBound =
    if left = 0 then
        @{maximum = maximum, status = LigationInputReady()}
    else if not(ot_layout_charge(remaining, 1)) then
        @{maximum = 0, status = LigationInputBudget()}
    else let
        val rule = gsub_ligature_rule_in(b, s, i)
    in
        rules(left - 1, b, s, i + 1, max(maximum, gsub_ligature_rule_size_in(b, rule)), remaining)
    end

implement gsub_ligature_info_input_in{nb,m}(b, info, glyph, remaining) = let
    val c = ot_coverage_slot_bound{nb,m}(b, info.coverage, glyph)
in
    if not(c.found) then
        @{maximum = 0, status = LigationInputReady()}
    else let
        val child = gsub_ligature_set_at(b, info, c.at)
        val n = gsub_ligature_set_count_in(b, child)
    in
        rules(n, b, child.span, 0, 0, remaining)
    end
end
