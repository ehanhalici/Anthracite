staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"

fun ot_substitution_graph_child{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    index: int
): OtExtensionRead(1)
fun ot_substitution_graph_entry{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: OtGlyphCount,
    lookups: int
): OtSubstitutionGraphEntryRead(nb)
fun ot_substitution_direct{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: OtGlyphCount,
    a: OtLookupKind(1)
): OtSubstitutionGraphEntryRead(nb)
fun ot_substitution_context_tables{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int,
    lookups: int,
    mode: OtContextMode
): OtSubstitutionContextTablesRead(nb)
fun ot_substitution_context_dispose{m:int}(slot: OtSubstitutionContextOf(m)): void
fun ot_substitution_context_list_dispose{m,n:nat}(xs: list_vt(OtSubstitutionContextOf(m), n)): void
fun ot_substitution_contexts_make{m,n:nat}(
    xs: list_vt(OtSubstitutionContextOf(m), n),
    n: int(n)
): OtSubstitutionContexts(m, n, n)
fun ot_substitution_contexts_dispose{m,n,i:nat | i <= n}(t: OtSubstitutionContexts(m, n, i)): void
fun ot_substitution_graph_entry_dispose{m:int}(entry: OtSubstitutionGraphEntryOf(m)): void
fun ot_substitution_graph_list_dispose{m,n:nat}(xs: list_vt(OtSubstitutionGraphEntryOf(m), n)): void
fun ot_substitution_graph_entries_make{m,n:nat}(
    xs: list_vt(OtSubstitutionGraphEntryOf(m), n),
    n: int(n)
): OtSubstitutionGraphEntries(m, n, n)
fun ot_substitution_graph_entries_dispose{m,n,i:nat | i <= n}(
    t: OtSubstitutionGraphEntries(m, n, i)
): void
fun ot_substitution_graph_entry_limits{m:nat}(
    entry: !OtSubstitutionGraphEntryOf(m)
): OtContextLimits
fun ot_substitution_graph_entry_bytes{m:nat}(entry: !OtSubstitutionGraphEntryOf(m)): llint
fun ot_substitution_graph_limits(first: OtContextLimits, second: OtContextLimits): OtContextLimits
