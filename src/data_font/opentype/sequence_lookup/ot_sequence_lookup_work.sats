staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"

fun ot_sequence_action_matches{kind:int}(
    domain: GsubSequenceDomain(kind),
    action: OtLookupKind(1)
):<> bool
fun ot_sequence_tables_make{m:nat}{n:nat | n <= SZ_MAX}(
    image: int(m),
    count: int(n)
):<1> OtSequenceTables(m, n, 0)
fun ot_sequence_tables_append{m,n,i:nat | i < n}(
    tables: OtSequenceTables(m, n, i),
    info: GsubSequenceInfoOf(m)
):<!wrt> OtSequenceTables(m, n, i + 1)
fun ot_sequence_tables_count{m,n:nat}(tables: !OtSequenceTables(m, n, n)):<> int(n)
fun ot_sequence_tables_get{m,n,k:nat | k < n}(
    tables: !OtSequenceTables(m, n, n),
    index: int(k)
):<> GsubSequenceInfoOf(m)
fun ot_sequence_tables_dispose{m,n,i:nat}(tables: OtSequenceTables(m, n, i)):<1> void
fun ot_sequence_tables_read{kind:int}{nb:nat}(
    b: !BufN(nb),
    header: OtLookupInfo(1),
    glyphs: OtGlyphCount,
    domain: GsubSequenceDomain(kind)
):<1> OtSequenceTablesRead(nb)
fun ot_sequence_payload{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    action: OtLookupKind(1),
    glyphs: OtGlyphCount,
    domain: GsubSequenceDomain(kind),
    remaining: &WorkLeft >> WorkLeft
):<1> GsubSequenceBoundRead(kind, nb)
