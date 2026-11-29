staload "mem.sats"
staload "data_text/unicode/unicode_db.sats"

typedef SourceBoundaries = @{
    previous = int,
    lower = int,
    upper = int,
    next = int
}

(* None when the arguments do not describe a readable span with
   0 <= offset <= length <= capacity: the caller owns the rejection. *)
fun source_grapheme_query(
    db: !UnicodeDb,
    source: !Buf,
    length: int,
    offset: int
): Option_vt(SourceBoundaries)
