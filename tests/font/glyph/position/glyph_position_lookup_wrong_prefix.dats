#include "share/atspre_staload.hats"
staload "mem.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"

fun illegal{m:nat}(
    header: OtLookupInfo(2),
    kind: OtLookupKind(2),
    xs: OtPositionTables(m, 2, 1)
): OtPositionLookupOf(m) = OtPositionLookupAt(header, kind, 128, xs)
