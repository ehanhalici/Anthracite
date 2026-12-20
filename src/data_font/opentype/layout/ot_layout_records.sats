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
):<1> [c:nat | c <= 65535] OtRecordsAt(o, l, h, c)
fun ot_records_fit{o,l,h,c:nat | h <= 4; c <= 65535}(
    records: OtRecordsAt(o, l, h, c)
):<> bool(h + 6 * c <= l)
fun ot_record_tag_n{n,o,l,h,c,i:nat | o + l <= n; h <= 4; c <= 65535; h + 6 * c <= l; i < c}(
    b: !BufN(n),
    records: OtRecordsAt(o, l, h, c),
    index: int(i)
):<1> OtTag
fun ot_record_code_n{n,o,l,h,c,i:nat | o + l <= n; h <= 4; c <= 65535; h + 6 * c <= l; i < c}(
    b: !BufN(n),
    records: OtRecordsAt(o, l, h, c),
    index: int(i)
):<1> OtTagCode
fun ot_record_child_n{n,o,l,h,c,i:nat | o + l <= n; h <= 4; c <= 65535; h + 6 * c <= l; i < c}(
    b: !BufN(n),
    records: OtRecordsAt(o, l, h, c),
    index: int(i)
):<1> OtChildOf(n)
(* Tags valid and ascending (repeated allowed), every child present / and pairwise distinct; a
   violation is an order error at the list's span. *)
fun ot_records_repeated_n{n,o,l,h,c:nat | o + l <= n; h <= 4; c <= 65535; h + 6 * c <= l}(
    b: !BufN(n),
    records: OtRecordsAt(o, l, h, c)
):<1> Option_vt(OtError)
fun ot_records_unique_n{n,o,l,h,c:nat | o + l <= n; h <= 4; c <= 65535; h + 6 * c <= l}(
    b: !BufN(n),
    records: OtRecordsAt(o, l, h, c)
):<1> Option_vt(OtError)
(* The list of a span inside the first m bytes of the image, read with an image of nb >= m bytes: a header
   past the span (a font whose table is shorter than its list head) is a list of no rows, logged. *)
fun ot_record_list_at{nb,m:nat}{o,l,h:nat | o + l <= m; m <= nb; 2 <= h; h <= 4}(
    b: !BufN(nb),
    span: OtSpanAt(o, l),
    header: int(h)
):<1> OtRecordListOf(m)
(* The row of a uint16 index; a row outside the list answers the invalid tag 0 / child. *)
fun ot_record_tag_at{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    records: OtRecordListOf(m),
    index: natLte(65535)
):<1> OtTag
fun ot_record_child_at{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    records: OtRecordListOf(m),
    index: natLte(65535)
):<1> OtChildOf(m)
(* The face for a caller whose index is a plain number: it is lifted at this entry and a
   row outside 0..65535 answers like a row outside the list. *)
fun ot_record_tag{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    records: OtRecordListOf(m),
    index: Int
):<1> OtTag
fun ot_record_find_in{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    records: OtRecordListOf(m),
    tag: OtTag
):<1> OtRecordIndexOf
