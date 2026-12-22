staload "mem.sats"
staload "effect/need.sats"

(* The bytes of a file as the reader in src/os (and src/ingress) delivers them,
   or why they are not there (IngressError, effect/need.sats). The parsers of this
   module and its users take this value: they never open a file themselves. *)
datavtype TextFileResult =
      TextFile of Buf
    | TextFileError of IngressError

fun text_file_free(r: TextFileResult):<1> void

(* Every scan below reads the range [p, endpos] of a caller's line: the start is a natural at most
   the end, so a scan has no rejected input, and its result lies in the same range. The static span
   endpos - p is the scan measure. A byte past the logical length of the buffer reads as no byte
   (buf_peek), which matches no value, blank or digit. *)

(* The line end at or after p: the next LF, else endpos. *)
fn text_line_span{len,p:nat | p <= len}(
    b: !Buf,
    p: int(p),
    endpos: int(len)
):<1> [f:int | p <= f; f <= len] int(f)
(* The first position in [p, endpos) holding value, else endpos. *)
fn text_find_span{len,p:nat | p <= len}(
    b: !Buf,
    p: int(p),
    endpos: int(len),
    value: natLt(256)
):<1> [q:int | p <= q; q <= len] int(q)
(* The first position at or after p that is not blank (space, tab, CR), else endpos. *)
fn text_skip_span{len,p:nat | p <= len}(
    b: !Buf,
    p: int(p),
    endpos: int(len)
):<1> [q:int | p <= q; q <= len] int(q)
(* Hex scalar value and the position after it, both within [p, endpos]; no digit gives 0 at p, a
   value past 2^31 - 1 gives ~1. Two characters hold a byte. *)
fn text_hex_span{len,p:nat | p <= len}(b: !Buf, p: int(p), endpos: int(len)):<1> [q:int |
    p <= q;
    q <= len
] @([r:int | r + 1 >= 0; len - p != 2 || (0 <= r && r <= 255)] int(r), int(q))
(* True iff the bytes at start are the whole token, inside [start, endpos], and the token ends
   at endpos or before a delimiter (blank, '#', ';'). *)
fun text_token_is{len,p:nat | p <= len}(
    b: !Buf,
    start: int(p),
    endpos: int(len),
    token: string
):<1> bool
