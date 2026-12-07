#include "share/atspre_staload.hats"
staload "mem.sats"
staload "data_font/opentype/position_lookup/ot_position_graph_types.sats"

fun illegal(xs: OtPositionGraphEntries(8, 2, 1)): OtPositionGraph =
    OtPositionGraph(8, OtPositionGraphAt(3, 128, @{back = 0, input = 1, look = 0}, xs))
