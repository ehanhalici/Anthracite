staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "data_text/bidi/bidi_line.sats"
(* n scalars: the level and base columns hold n bytes, the paragraph-end column
   4*n bytes, checked once where they are allocated. *)
datavtype BidiDocumentOf(n:int) = {a,b,c:nat | n <= a; n <= b; 4*n <= c}
  BidiDocument(n) of (BufN(a), BufN(b), BufN(c), int(n))
vtypedef BidiDocument = [n:nat] BidiDocumentOf(n)
(* Zeroed columns for n scalars, filled by bidi_document_store. *)
fun bidi_document_blank{n:nat}(count: int(n)): BidiDocumentOf(n)
(* A scalar index from outside, parsed once against the count: the only
   run-time check of this owner (it stops the process when out of range). *)
fun bidi_document_ix{n:nat}(document: !BidiDocumentOf(n), i: int): Ix(n)
fun bidi_document_store_at{n:nat}{i:nat | i < n}(document: !BidiDocumentOf(n), i: int(i), level: int, base: int, paragraph_end: int): void
fun bidi_document_level_at{n:nat}{i:nat | i < n}(document: !BidiDocumentOf(n), i: int(i)): int
fun bidi_document_base_at{n:nat}{i:nat | i < n}(document: !BidiDocumentOf(n), i: int(i)): int
fun bidi_document_paragraph_end_at{n:nat}{i:nat | i < n}(document: !BidiDocumentOf(n), i: int(i)): int
fun bidi_document_store{n:nat}(document: !BidiDocumentOf(n), i: int, level: int, base: int, paragraph_end: int): void
datavtype BidiDocumentBuilt = {n:nat} DocumentBuilt of BidiDocumentOf(n) | DocumentRejected of ()
fun bidi_document_make(map: !PropertyMap(2), text: !ScalarText, brackets: !BidiBrackets, direction: ParagraphDirection): BidiDocumentBuilt
fun bidi_document_count{n:nat}(document: !BidiDocumentOf(n)): int(n)
fun bidi_document_level{n:nat}(document: !BidiDocumentOf(n), i: int): int
fun bidi_document_base{n:nat}(document: !BidiDocumentOf(n), i: int): int
fun bidi_document_paragraph_end{n:nat}(document: !BidiDocumentOf(n), i: int): int
fun bidi_document_dispose(document: BidiDocument): void
(* Borrow paragraph levels; L1 changes only this line's temporary work buffer.
   The result maps visual positions to original source scalar indices. *)
datavtype BidiLineOrdered = {t:nat} LineOrdered of BidiOrderOf(t) | LineRejected of ()
(* LineRejected unless the line lies inside one paragraph of the document of this text. *)
fun bidi_document_line(document: !BidiDocument, map: !PropertyMap(2), text: !ScalarText, start: int, finish: int): BidiLineOrdered
