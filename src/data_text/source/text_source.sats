staload "mem.sats"

datavtype TextFileResult = TextFile of Buf | TextFileError of int
fun text_file_read(path: string): TextFileResult
fun text_skip_space(b: !Buf, p: int, endpos: int): int
fun text_line_end(b: !Buf, p: int, endpos: int): int
(* Line end within [p, endpos]: the static span endpos - p is the scan measure. *)
fun text_line_span{len,p:nat | p <= len}(b: !Buf, p: int(p), endpos: int(len)): [f:int | p <= f; f <= len] int(f)
fun text_skip_span{len,p:nat | p <= len}(b: !Buf, p: int(p), endpos: int(len)): [q:int | p <= q; q <= len] int(q)
(* Hex scalar value and the position after it, both within [p, endpos]. *)
fun text_hex_span{len,p:nat | p <= len}(b: !Buf, p: int(p), endpos: int(len)): [q:int | p <= q; q <= len] @([r:int | r + 1 >= 0] int(r), int(q))
fun text_find_byte(b: !Buf, p: int, endpos: int, value: int): int
fun text_hex(b: !Buf, p: &int >> _, endpos: int): [r:int | r + 1 >= 0] int(r)
fun text_token_is(b: !Buf, start: int, endpos: int, token: string): bool
