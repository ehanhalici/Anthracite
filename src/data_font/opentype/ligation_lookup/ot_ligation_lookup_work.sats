staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"

fun ot_ligation_tables_make{m:nat}{n:nat | n <= SZ_MAX}(
    image: int(m),
    n: int(n)
):<1> OtLigationTables(m, n, 0)
fun ot_ligation_tables_append{m,n,i:nat | i < n}(
    t: OtLigationTables(m, n, i),
    info: GsubLigatureInfoOf(m)
):<!wrt> OtLigationTables(m, n, i + 1)
fun ot_ligation_tables_get{m,n,i,k:nat | k < i; i <= n}(
    t: !OtLigationTables(m, n, i),
    index: int(k)
):<> GsubLigatureInfoOf(m)
fun ot_ligation_tables_dispose{m,n,i:nat | i <= n}(t: OtLigationTables(m, n, i)):<1> void
fun ot_ligation_tables_read{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: OtGlyphCount,
    maximum: &natLte(65535) >> natLte(65535)
):<1> OtLigationTablesRead(nb)
fun ot_ligation_payload{nb:nat}(
    b: !BufN(nb),
    s: OtSpan,
    glyphs: OtGlyphCount,
    action: OtLookupKind(1)
):<1> GsubLigatureBoundRead(nb)

(* Whether the work budget paid the cost of a subtable; LigationUnread is a subtable whose sets and rules the
   image does not hold (none of a validated table). *)
datatype OtLigationCharge =
      LigationPaid
    | LigationUnpaid
    | LigationUnread

fun ot_ligation_charge{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    info: GsubLigatureInfoOf(m),
    remaining: &WorkLeft >> WorkLeft
):<1> OtLigationCharge
fun ot_ligation_tables_query_n{m,n,c,nb:nat | m <= nb}{k,s:nat | s < k; k <= c; k <= SZ_MAX}(
    b: !BufN(nb),
    t: !OtLigationTables(m, n, n),
    input: !arrayptr(natLte(65535), c),
    count: int(k),
    start: int(s),
    remaining: &WorkLeft >> WorkLeft
):<1> GsubLigatureMatch
fun ot_ligation_tables_input_n{m,n,nb:nat | m <= nb}(
    b: !BufN(nb),
    t: !OtLigationTables(m, n, n),
    glyph: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
):<1> GsubLigatureInputBound
