staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

(* The same over the image while the table is parsed. The count of a list is read at
   header - 2; its rows are proven inside the span once ot_records_fit holds, and every
   read of a fitting list is a proven index. The header is 2 or 4 bytes (h <= 4). *)
fun ot_record_head_n{n,o,l,h:nat | o + l <= n; 2 <= h; h <= l; h <= 4}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    header: int(h)
): [c:nat | c <= 65535] OtRecordsAt(o, l, h, c)
fun ot_records_fit{o,l,h,c:nat | h <= 4; c <= 65535}(
    records: OtRecordsAt(o, l, h, c)
): bool(h + 6 * c <= l)
fun ot_record_tag_n{n,o,l,h,c,i:nat | o + l <= n; h <= 4; c <= 65535; h + 6 * c <= l; i < c}(
    b: !BufN(n),
    records: OtRecordsAt(o, l, h, c),
    index: int(i)
): OtTag
fun ot_record_code_n{n,o,l,h,c,i:nat | o + l <= n; h <= 4; c <= 65535; h + 6 * c <= l; i < c}(
    b: !BufN(n),
    records: OtRecordsAt(o, l, h, c),
    index: int(i)
): OtTagCode
fun ot_record_child_n{n,o,l,h,c,i:nat | o + l <= n; h <= 4; c <= 65535; h + 6 * c <= l; i < c}(
    b: !BufN(n),
    records: OtRecordsAt(o, l, h, c),
    index: int(i)
): OtChildOf(n)
(* Tags valid and ascending (repeated allowed), every child present / and pairwise distinct. *)
fun ot_records_repeated_n{n,o,l,h,c:nat | o + l <= n; h <= 4; c <= 65535; h + 6 * c <= l}(
    b: !BufN(n),
    records: OtRecordsAt(o, l, h, c)
): bool
fun ot_records_unique_n{n,o,l,h,c:nat | o + l <= n; h <= 4; c <= 65535; h + 6 * c <= l}(
    b: !BufN(n),
    records: OtRecordsAt(o, l, h, c)
): bool
(* A stored list (descriptor kept by the caller) over the indexed image: the list is bound to
   it once (span inside, rows inside the span); one that does not bind is logged, never read. *)
fun ot_record_list_in{n:nat}(b: !BufN(n), span: OtSpan, header: natLte(4)): OtRecordList
(* The row of a uint16 index; a row outside the list answers the invalid tag 0 / child. *)
fun ot_record_tag_at{n:nat}(b: !BufN(n), records: OtRecordList, index: natLte(65535)): OtTag
fun ot_record_child_at{n:nat}(b: !BufN(n), records: OtRecordList, index: natLte(65535)): OtChild
(* The faces for a caller whose index is a plain number: it is lifted at this entry and a
   row outside 0..65535 answers like a row outside the list. *)
fun ot_record_tag{n:nat}(b: !BufN(n), records: OtRecordList, index: int): OtTag
fun ot_record_child{n:nat}(b: !BufN(n), records: OtRecordList, index: int): OtChild
fun ot_record_find_in{n:nat}(b: !BufN(n), records: OtRecordList, tag: OtTag): OtRecordIndexOf
