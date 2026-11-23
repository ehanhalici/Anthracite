staload "mem.sats"
fun text_field(source: !Buf, start: int, finish: int, index: int): int
(* No digits or past the 31-bit range gives minus one; the range is in the type. *)
fun text_decimal(source: !Buf, position: &int >> _, finish: int): [r:int | r + 1 >= 0] int(r)
fun text_token_end(source: !Buf, start: int, finish: int): int
