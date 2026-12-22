staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_db.sats"

(* Offsets inside the queried text, whose length is a buffer's: sizes. *)
typedef SourceBoundaries = @{
    previous = Sz,
    lower = Sz,
    upper = Sz,
    next = Sz
}

(* The boundaries around offset in the text source holds (its length); None when offset is past the
   text: the caller owns the rejection. *)
fun source_grapheme_query(db: !UnicodeDb, source: !Buf, offset: Nat):<1> Option_vt(SourceBoundaries)
