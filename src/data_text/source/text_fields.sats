staload "mem.sats"

(* The start of field index within [start, finish] (fields end at a semicolon), or finish when the
   line has fewer fields. *)
fn text_field_span{len,p,i:nat | p <= len}(
    source: !Buf,
    start: int(p),
    finish: int(len),
    index: int(i)
):<1> [q:int | p <= q; q <= len] int(q)
(* The decimal number at start and the position after its digits, within [start, finish]. No digit
   gives ~1 at start; a number past 2^31 - 1 gives ~1 at the digit that would overflow. *)
fn text_decimal_span{len,p:nat | p <= len}(
    source: !Buf,
    start: int(p),
    finish: int(len)
):<1> [q:int | p <= q; q <= len] @([r:int | r + 1 >= 0] int(r), int(q))
