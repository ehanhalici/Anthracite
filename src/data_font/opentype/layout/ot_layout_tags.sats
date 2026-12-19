staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

fun ot_tag_of_string(text: string):<1> Option_vt(OtTag)
fun ot_tag_valid(code: OtTagCode):<> bool
fun ot_tag_default():<> OtTag
fun ot_tag_at_n{n,o,l,r:nat | o + l <= n; r + 4 <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    relative: int(r)
):<1> OtTag
(* The word of that tag, with the range the reader proves. *)
fun ot_tag_code_n{n,o,l,r:nat | o + l <= n; r + 4 <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    relative: int(r)
):<1> OtTagCode
