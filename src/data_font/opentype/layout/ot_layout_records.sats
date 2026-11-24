staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
fun ot_record_tag(b: !Buf,records: OtRecordList,index: int): OtTag
fun ot_record_child(b: !Buf,records: OtRecordList,index: int): OtChild
fun ot_records_unique(b: !Buf,records: OtRecordList): bool
fun ot_records_repeated(b: !Buf,records: OtRecordList): bool
fun ot_record_find(b: !Buf,records: OtRecordList,tag: OtTag): OtIndex
fun ot_record_list(b: !Buf,span: OtSpan,header: int): OtRecordList
(* The same over the image while the table is parsed. The count of a list is read at
   header - 2; its rows are proven inside the span once ot_records_fit holds, and every
   read of a fitting list is a proven index. *)
fun ot_record_head_n{n,o,l,h:nat | o + l <= n; 2 <= h; h <= l}(b: !BufN(n),span: OtSpanAt(o,l),header: int(h)): [c:nat | c <= 65535] OtRecordsAt(o,l,h,c)
fun ot_records_fit{o,l,h,c:nat}(records: OtRecordsAt(o,l,h,c)): bool(h + 6*c <= l)
fun ot_record_tag_n{n,o,l,h,c,i:nat | o + l <= n; h + 6*c <= l; i < c}(b: !BufN(n),records: OtRecordsAt(o,l,h,c),index: int(i)): OtTag
fun ot_record_child_n{n,o,l,h,c,i:nat | o + l <= n; h + 6*c <= l; i < c}(b: !BufN(n),records: OtRecordsAt(o,l,h,c),index: int(i)): OtChildOf(n)
(* Tags valid and ascending (repeated allowed), every child present / and pairwise distinct. *)
fun ot_records_repeated_n{n,o,l,h,c:nat | o + l <= n; h + 6*c <= l}(b: !BufN(n),records: OtRecordsAt(o,l,h,c)): bool
fun ot_records_unique_n{n,o,l,h,c:nat | o + l <= n; h + 6*c <= l}(b: !BufN(n),records: OtRecordsAt(o,l,h,c)): bool
(* A stored list (descriptor kept by the caller) over the indexed image: the list is bound to
   it once (span inside, rows inside the span); one that does not bind is logged, never read. *)
fun ot_record_list_in{n:nat}(b: !BufN(n),span: OtSpan,header: int): OtRecordList
fun ot_record_tag_in{n:nat}(b: !BufN(n),records: OtRecordList,index: int): OtTag
fun ot_record_child_in{n:nat}(b: !BufN(n),records: OtRecordList,index: int): OtChild
fun ot_record_find_in{n:nat}(b: !BufN(n),records: OtRecordList,tag: OtTag): OtIndex
