staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_db.sats"

(* Offsets inside the queried span, whose length is at most the capacity of its buffer: sizes. *)
typedef SourceBoundaries = @{
    previous = Sz,
    lower = Sz,
    upper = Sz,
    next = Sz
}

(* None when the arguments do not describe a readable span with
   0 <= offset <= length <= capacity: the caller owns the rejection. *)
fun source_grapheme_query(
    db: !UnicodeDb,
    source: !Buf,
    length: int,
    offset: int
):<1> Option_vt(SourceBoundaries)
