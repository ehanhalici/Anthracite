staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
fun ot_tag_of_string(text: string): Option_vt(OtTag)
fun ot_tag_valid(code: int): bool
fun ot_tag_at(b: !Buf,span: OtSpan,relative: int): OtTag
fun ot_tag_default(): OtTag
fun ot_tag_at_n{n,o,l,r:nat | o + l <= n; r + 4 <= l}(b: !BufN(n),span: OtSpanAt(o,l),relative: int(r)): OtTag
(* The tag at a stored offset of a span over the indexed image: the span and the four bytes are
   checked once; one outside the image is logged and answers the invalid tag 0. *)
fun ot_tag_at_in{n:nat}(b: !BufN(n),span: OtSpan,relative: int): OtTag
