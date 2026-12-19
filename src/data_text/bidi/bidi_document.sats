staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "data_text/bidi/bidi_line.sats"

(* n scalars: the level and base columns hold n bytes, the paragraph-end column
   4*n bytes, checked once where they are allocated; n is a size (n <= SZ_MAX). *)
datavtype BidiDocumentOf(n:int) =
    {a,b,c:nat | n <= a; n <= b; 4 * n <= c; n <= SZ_MAX} BidiDocument(n) of (
        BufN(a),
        BufN(b),
        BufN(c),
        int(n)
    )

vtypedef BidiDocument = [n:nat] BidiDocumentOf(n)

(* Zeroed columns for n scalars, filled by bidi_document_store. *)
fun bidi_document_blank{n:nat | 4 * n <= SZ_MAX}(count: int(n)):<1> BidiDocumentOf(n)
fun bidi_document_store_at{n:nat}{i:nat | i < n}(
    document: !BidiDocumentOf(n),
    i: int(i),
    level: int,
    base: int,
    paragraph_end: int
):<!wrt> void
fun bidi_document_level_at{n:nat}{i:nat | i < n}(
    document: !BidiDocumentOf(n),
    i: int(i)
):<!wrt> [l:nat | l < 256] int(l)
fun bidi_document_base_at{n:nat}{i:nat | i < n}(
    document: !BidiDocumentOf(n),
    i: int(i)
):<!wrt> BidiLevel
(* The end of the paragraph holding scalar i: a stored word, read through a checked reader so it is at most n
   (a larger word is logged and read as n). *)
fn bidi_document_paragraph_end_at{n:nat}{i:nat | i < n}(
    document: !BidiDocumentOf(n),
    i: int(i)
):<1> [e:nat | e <= n] int(e)

(* The document of a text of k scalars has k entries. *)
datavtype BidiDocumentBuilt(k:int) =
      {k:nat} DocumentBuilt(k) of BidiDocumentOf(k)
    | DocumentRejected(k) of ()

fun bidi_document_make{k:nat}(
    map: !PropertyMap(2),
    text: !ScalarTextOf(k),
    brackets: !BidiBrackets,
    direction: ParagraphDirection
):<1> BidiDocumentBuilt(k)
fn bidi_document_count{n:nat}(document: !BidiDocumentOf(n)):<> [n <= SZ_MAX] int(n)
fun bidi_document_dispose(document: BidiDocument):<1> void

(* Borrow paragraph levels; L1 changes only this line's temporary work buffer.
   The result maps visual positions to original source scalar indices. *)
datavtype BidiLineOrdered =
      {t:nat} LineOrdered of BidiOrderOf(t)
    | LineRejected of ()

(* LineRejected unless the line lies inside one paragraph of the document of this text. *)
fun bidi_document_line{k:nat}{s,f:int}(
    document: !BidiDocumentOf(k),
    map: !PropertyMap(2),
    text: !ScalarTextOf(k),
    start: int(s),
    finish: int(f)
):<1> BidiLineOrdered
