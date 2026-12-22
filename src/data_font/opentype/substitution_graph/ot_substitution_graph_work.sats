staload "foundation/arith.sats"
staload "mem.sats"
staload "foundation/mem_bytes.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/context/ot_context_slots.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"

fun ot_substitution_graph_child{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    index: natLte(65535)
):<1> OtExtensionRead(1)
fun ot_substitution_graph_entry{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: OtGlyphCount,
    lookups: natLte(65535)
):<1> OtSubstitutionGraphEntryRead(nb)
fun ot_substitution_direct{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: OtGlyphCount,
    a: OtLookupKind(1)
):<1> OtSubstitutionGraphEntryRead(nb)
fun ot_substitution_context_tables{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: OtGlyphCount,
    lookups: natLte(65535),
    mode: OtContextMode
):<1> OtContextTablesRead(1, nb)
fun ot_substitution_graph_entry_dispose{m:int}(entry: OtSubstitutionGraphEntryOf(m)):<1> void
fun ot_substitution_graph_list_dispose{m,n:nat}(
    xs: list_vt(OtSubstitutionGraphEntryOf(m), n)
):<1> void
fun ot_substitution_graph_entries_make{m,n:nat | n <= SZ_MAX}(
    xs: list_vt(OtSubstitutionGraphEntryOf(m), n),
    n: int(n)
):<1> OtSubstitutionGraphEntries(m, n, n)
fun ot_substitution_graph_entries_dispose{m,n,i:nat | i <= n}(
    t: OtSubstitutionGraphEntries(m, n, i)
):<1> void
fun ot_substitution_graph_entry_limits{m:nat}(
    entry: !OtSubstitutionGraphEntryOf(m)
):<1> OtContextLimits
fun ot_substitution_graph_entry_bytes{m:nat}(entry: !OtSubstitutionGraphEntryOf(m)):<1> MemBytes
fun ot_substitution_graph_limits(first: OtContextLimits, second: OtContextLimits):<> OtContextLimits
