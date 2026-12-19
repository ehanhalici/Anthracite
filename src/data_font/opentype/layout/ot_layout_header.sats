staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

datavtype OtLayoutHeaderRead =
      HeaderAccepted of OtLayoutInfo
    | HeaderRejected of OtError

fun ot_layout_header_parse(b: !Buf, span: OtSpan):<1> OtLayoutHeaderRead

datavtype OtLayoutHeaderReadOf(n:int) =
      HeaderAcceptedOf(n) of OtLayoutInfoOf(n)
    | HeaderRejectedOf(n) of OtError

(* The header of a table proven inside the image: every offset and count is a proven read. *)
fun ot_layout_header_parse_n{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    span: OtSpanAt(o, l)
):<1> OtLayoutHeaderReadOf(n)
(* The stored (unindexed) form of a parsed header. *)
fun ot_layout_info_of{n:nat}(info: OtLayoutInfoOf(n)):<> OtLayoutInfo
(* A stored descriptor bound to the image of n bytes: every span inside it, every header inside
   its span and every count a uint16 (one comparison each). None when one is not: the caller
   rejects the table with OtBounds, visibly. *)
fun ot_layout_info_bind{n:nat}(b: !BufN(n), info: &OtLayoutInfo):<> Option_vt(OtLayoutInfoOf(n))
