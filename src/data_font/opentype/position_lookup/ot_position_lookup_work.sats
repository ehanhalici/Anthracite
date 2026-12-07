staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"

fun ot_position_payload_parse{nb:nat}(
    b: !BufN(nb),
    s: OtSpan,
    glyphs: int,
    action: OtLookupKind(2)
): OtPositionPayloadRead(nb)
fun ot_position_payload_resolve{nb:nat}(
    b: !BufN(nb),
    s: OtSpan,
    glyphs: int,
    action: OtLookupKind(2)
): OtPositionPayloadRead(nb)
fun ot_position_payload_dispose{m:int}(payload: OtPositionPayloadOf(m)): void
fun ot_position_payload_bytes{m:nat}(payload: !OtPositionPayloadOf(m)): llint
fun ot_position_payload_action{m:nat}(
    payload: !OtPositionPayloadOf(m),
    fallback: OtLookupKind(2)
): OtLookupKind(2)
(* The remaining work budget is a llint: a charge subtracts a cost of the same type, so no
   narrowing to int is needed. *)
fun ot_position_payload_charge{m:nat}(
    payload: !OtPositionPayloadOf(m),
    remaining: &llint >> _
): bool
fun ot_position_tables_read{nb:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(2),
    glyphs: int
): OtPositionTablesRead(nb)
fun ot_position_tables_make{m,n:nat}(
    rows: list_vt(OtPositionPayloadOf(m), n),
    count: int(n)
): OtPositionTables(m, n, n)
fun ot_position_payload_list_dispose{m,n:nat}(rows: list_vt(OtPositionPayloadOf(m), n)): void
fun ot_position_tables_dispose{m:int}{n,i:nat | i <= n}(tables: OtPositionTables(m, n, i)): void
fun ot_position_tables_action{m,n:nat}(
    tables: !OtPositionTables(m, n, n),
    fallback: OtLookupKind(2)
): OtLookupKind(2)
