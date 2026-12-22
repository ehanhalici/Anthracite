staload "foundation/arith.sats"
staload "mem.sats"
staload "foundation/mem_bytes.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"

fun ot_position_payload_parse{nb:nat}(
    b: !BufN(nb),
    s: OtSpan,
    glyphs: OtGlyphCount,
    action: OtLookupKind(2)
):<1> OtPositionPayloadRead(nb)
fun ot_position_payload_resolve{nb:nat}(
    b: !BufN(nb),
    s: OtSpan,
    glyphs: OtGlyphCount,
    action: OtLookupKind(2)
):<1> OtPositionPayloadRead(nb)
fun ot_position_payload_dispose{m:int}(payload: OtPositionPayloadOf(m)):<1> void
fun ot_position_payload_bytes{m:nat}(payload: !OtPositionPayloadOf(m)):<> MemBytes
fun ot_position_payload_action{m:nat}(
    payload: !OtPositionPayloadOf(m),
    fallback: OtLookupKind(2)
):<> OtLookupKind(2)
(* The remaining work budget is a byte count (MemBytes): a charge subtracts a cost no larger than
   it, so no narrowing to int is needed and the rest stays a natural. *)
fun ot_position_payload_charge{m:nat}(
    payload: !OtPositionPayloadOf(m),
    remaining: &MemBytes >> MemBytes
):<!wrt> bool
fun ot_position_tables_read{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(2),
    glyphs: OtGlyphCount
):<1> OtPositionTablesRead(nb)
fun ot_position_tables_make{m,n:nat | n <= SZ_MAX}(
    rows: list_vt(OtPositionPayloadOf(m), n),
    count: int(n)
):<1> OtPositionTables(m, n, n)
fun ot_position_payload_list_dispose{m,n:nat}(rows: list_vt(OtPositionPayloadOf(m), n)):<1> void
fun ot_position_tables_dispose{m:int}{n,i:nat | i <= n}(tables: OtPositionTables(m, n, i)):<1> void
fun ot_position_tables_action{m,n:nat}(
    tables: !OtPositionTables(m, n, n),
    fallback: OtLookupKind(2)
):<1> OtLookupKind(2)
