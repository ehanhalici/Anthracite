#include "share/atspre_staload.hats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_work.sats"
fun illegal{c,nb:nat}(b: !BufN(nb),t: !OtLigationTables(2,1),input: !BufN(c),remaining: &int >> _): GsubLigatureMatch =
  ot_ligation_tables_query_n(b,t,input,2,0,remaining)
