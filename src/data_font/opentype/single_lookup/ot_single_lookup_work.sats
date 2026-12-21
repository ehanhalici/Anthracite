staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"

fun ot_single_header_parse{nb:nat}(b: !BufN(nb), span: OtSpan):<1> OtSingleHeaderRead
fun ot_single_tables_make{m:nat}{n:nat | n <= SZ_MAX}(count: int(n)):<1> OtSingleTables(m, n, 0)
fun ot_single_tables_append{m,n,i:nat | i < n}(
    tables: OtSingleTables(m, n, i),
    info: GsubSingleInfoOf(m)
):<!wrt> OtSingleTables(m, n, i + 1)
fun ot_single_tables_count{m,n:nat}(tables: !OtSingleTables(m, n, n)):<> int(n)
fun ot_single_tables_get{m,n,k:nat | k < n}(
    tables: !OtSingleTables(m, n, n),
    index: int(k)
):<> GsubSingleInfoOf(m)
fun ot_single_tables_dispose{m,n,i:nat}(tables: OtSingleTables(m, n, i)):<1> void
fun ot_single_tables_read{nb:nat}(
    b: !BufN(nb),
    header: OtSingleHeader,
    glyphs: OtGlyphCount
):<1> OtSingleTablesRead(nb)
fun ot_single_payload{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    envelope: OtSingleEnvelope,
    glyphs: OtGlyphCount
):<1> GsubSingleBoundRead(nb)
