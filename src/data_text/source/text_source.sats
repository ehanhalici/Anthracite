staload "mem.sats"
staload "foundation/int_kinds.sats"

(* The bytes of a file as the reader in src/os (and src/ingress) delivers them,
   or the reader's error code. The parsers of this module and its users take
   this value: they never open a file themselves. *)
datavtype TextFileResult =
      TextFile of Buf
    | TextFileError of int

fun text_file_free(r: TextFileResult): void
(* The first position at or after p that is not blank (space, tab, CR), within endpos. A position that is
   negative or past endpos is rejected visibly and returned unchanged, and ~40 callers feed it from
   their own unindexed int positions, so the result stays a ByteOffset instead of a natural. *)
fun text_skip_space(b: !Buf, p: int, endpos: int): ByteOffset
(* The line end at or after p (the next LF, else endpos); ByteOffset for the same reason as text_skip_space. *)
fun text_line_end(b: !Buf, p: int, endpos: int): ByteOffset
(* Line end within [p, endpos]: the static span endpos - p is the scan measure. *)
fun text_line_span{len,p:nat | p <= len}(
    b: !Buf,
    p: int(p),
    endpos: int(len)
): [f:int | p <= f; f <= len] int(f)
(* The first position in [p, endpos) holding value, else endpos: the static span endpos - p is the
   scan measure. *)
fun text_find_span{len,p:nat | p <= len}(
    b: !Buf,
    p: int(p),
    endpos: int(len),
    value: int
): [q:int | p <= q; q <= len] int(q)
fun text_skip_span{len,p:nat | p <= len}(
    b: !Buf,
    p: int(p),
    endpos: int(len)
): [q:int | p <= q; q <= len] int(q)
(* Hex scalar value and the position after it, both within [p, endpos]. *)
fun text_hex_span{len,p:nat | p <= len}(
    b: !Buf,
    p: int(p),
    endpos: int(len)
): [q:int | p <= q; q <= len] @([r:int | r + 1 >= 0] int(r), int(q))
(* The first position at or after p holding value, else endpos; a rejected p is returned unchanged
   (ByteOffset for the same reason as text_skip_space). *)
fun text_find_byte(b: !Buf, p: int, endpos: int, value: int): ByteOffset
fun text_hex(b: !Buf, p: &int >> _, endpos: int): [r:int | r + 1 >= 0] int(r)
fun text_token_is(b: !Buf, start: int, endpos: int, token: string): bool
