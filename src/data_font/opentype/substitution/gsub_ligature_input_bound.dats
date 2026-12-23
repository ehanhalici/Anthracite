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

fn stopped(status: GsubLigatureInputStatus):<> GsubLigatureInputBound =
    @{maximum = 0, status = status}

(* One unit of the work budget per rule, as the match walk charges it. The rule of the step with left still to
   take is count - left. *)
fun rules{nb,o,l,c,n:nat | o + l <= nb; o + l <= SZ_MAX; c <= 65535; 2 + 2 * c <= l; n <= c} .<n>. (
    left: int(n),
    b: !BufN(nb),
    set: OtSpanAt(o, l),
    count: int(c),
    maximum: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
):<1> GsubLigatureInputBound =
    if left = 0 then
        @{maximum = maximum, status = LigationInputReady()}
    else if not(ot_layout_charge(remaining, 1)) then
        stopped(LigationInputBudget())
    else let
        val child = gsub_ligature_rule_at(b, set, count, count - left)
    in
        case+ child.kind of
        | ChildMissing() => stopped(LigationInputOffsetOutside())
        | ChildInvalid() => stopped(LigationInputOffsetOutside())
        | ChildPresent() => let
                val rule = gsub_ligature_rule_open(b, child.span)
            in
                if rule.held then
                    rules(left - 1, b, set, count, max(maximum, rule.size), remaining)
                else
                    stopped(LigationInputTableOutside())
            end
    end

implement gsub_ligature_info_input_in{nb,m}(b, info, glyph, remaining) = let
    val c = ot_coverage_slot_bound{nb,m}(b, info.coverage, glyph)
in
    if not(c.found) then
        @{maximum = 0, status = LigationInputReady()}
    else let
        val set = gsub_ligature_set_open(b, gsub_ligature_set_at(b, info, c.at))
    in
        if set.held then
            rules(set.count, b, set.span, set.count, 0, remaining)
        else
            stopped(LigationInputTableOutside())
    end
end
