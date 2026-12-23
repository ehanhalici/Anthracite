#include "share/atspre_staload.hats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_work.sats"

fun illegal{m,c,nb:nat | m <= nb; 2 <= c}(
    b: !BufN(nb),
    t: !OtLigationTables(m, 2, 1),
    input: !arrayptr(natLte(65535), c),
    remaining: &WorkLeft >> WorkLeft
): GsubLigatureMatch = ot_ligation_tables_query_n(b, t, input, 2, 0, remaining)
