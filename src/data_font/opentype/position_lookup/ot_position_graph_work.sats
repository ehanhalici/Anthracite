staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/context/ot_context_slots.sats"
staload "data_font/opentype/position_lookup/ot_position_graph_types.sats"

fun ot_position_graph_child{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(2),
    index: int
): OtExtensionRead(2)
fun ot_position_graph_entry{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int,
    lookups: int
): OtPositionGraphEntryRead(nb)
fun ot_position_context_tables{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(2),
    glyphs: int,
    lookups: int,
    mode: OtContextMode
): OtContextTablesRead(2, nb)
fun ot_position_graph_entry_dispose{m:int}(entry: OtPositionGraphEntry(m)): void
fun ot_position_graph_list_dispose{m,n:nat}(xs: list_vt(OtPositionGraphEntry(m), n)): void
fun ot_position_graph_entries_make{m,n:nat | n <= SZ_MAX}(
    xs: list_vt(OtPositionGraphEntry(m), n),
    n: int(n)
): OtPositionGraphEntries(m, n, n)
fun ot_position_graph_entries_dispose{m,n,i:nat | i <= n}(t: OtPositionGraphEntries(m, n, i)): void
fun ot_position_graph_entry_limits{m:int}(entry: !OtPositionGraphEntry(m)): OtContextLimits
fun ot_position_graph_entry_bytes{m:nat}(entry: !OtPositionGraphEntry(m)): llint
fun ot_position_graph_limits(first: OtContextLimits, second: OtContextLimits): OtContextLimits
