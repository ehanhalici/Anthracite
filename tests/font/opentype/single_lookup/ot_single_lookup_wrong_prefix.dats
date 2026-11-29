#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_work.sats"

extern fun unfinished_query{m:nat}(t: !OtSingleTables(m, 2, 1)): GsubSingleInfoOf(m)

implement unfinished_query(t) = ot_single_tables_get(t, 0)
