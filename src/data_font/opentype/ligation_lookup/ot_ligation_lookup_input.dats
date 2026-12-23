#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_info.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_work.sats"

fun walk{m,n,i:nat | i <= n}{nb:nat | m <= nb} .<n-i>. (
    index: int(i),
    b: !BufN(nb),
    t: !OtLigationTables(m, n, n),
    glyph: natLte(65535),
    maximum: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
):<1> GsubLigatureInputBound = let
    val+ OtLigationTables(rows, count, filled) = t
in
    if index = count then
        @{maximum = maximum, status = LigationInputReady()}
    else if not(ot_layout_charge(remaining, 1)) then
        @{maximum = 0, status = LigationInputBudget()}
    else let
        val r =
            gsub_ligature_info_input_in{nb,m}(b, ot_ligation_tables_get(t, index), glyph, remaining)
    in
        case+ r.status of
        | LigationInputBudget() => r
        | LigationInputTableOutside() => r
        | LigationInputOffsetOutside() => r
        | LigationInputReady() => walk(index + 1, b, t, glyph, max(maximum, r.maximum), remaining)
    end
end

implement ot_ligation_tables_input_n{m,n,nb}(b, t, glyph, remaining) =
    walk(0, b, t, glyph, 0, remaining)
