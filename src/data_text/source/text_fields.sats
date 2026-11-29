staload "mem.sats"
staload "foundation/int_kinds.sats"

(* The start of field index (fields end at a semicolon), or finish when there are fewer fields. The positions
   are the caller's unindexed ints and a rejected start is echoed back, so ByteOffset, not a natural. *)
fun text_field(source: !Buf, start: int, finish: int, index: int): ByteOffset
(* No digits or past the 31-bit range gives minus one; the range is in the type. *)
fun text_decimal(source: !Buf, position: &int >> _, finish: int): [r:int | r + 1 >= 0] int(r)
(* The end of the token at start (the first blank), or start for an empty range; ByteOffset as text_field. *)
fun text_token_end(source: !Buf, start: int, finish: int): ByteOffset
