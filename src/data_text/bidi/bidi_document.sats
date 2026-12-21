staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "data_text/bidi/bidi_line.sats"

(* A paragraph level as the base column stores it: one byte whose value, 0 or 1, is in its type. *)
typedef BidiBaseByte = [l:nat | l <= 1] char(l)
(* The end of a paragraph of a text of n scalars. *)
typedef ParagraphEnd(n:int) = [e:nat | e <= n] int(e)

(* n scalars: the level column holds n bytes, checked once where it is allocated (a byte is exactly
   a BidiLevel); the base and paragraph-end columns are typed columns of n entries, each in range
   where it is written, so a read needs no check; n is a size (n <= SZ_MAX). *)
datavtype BidiDocumentOf(n:int) =
    {a:nat | n <= a; n <= SZ_MAX} BidiDocument(n) of (
        BufN(a),
        arrayptr(BidiBaseByte, n),
        arrayptr(ParagraphEnd(n), n),
        int(n)
    )

vtypedef BidiDocument = [n:nat] BidiDocumentOf(n)

(* Zeroed columns for n scalars, filled by bidi_document_store_at. *)
fun bidi_document_blank{n:nat | 4 * n <= SZ_MAX}(count: int(n)):<1> BidiDocumentOf(n)
(* Scalar i lies in a paragraph that ends after it, inside the text. *)
fun bidi_document_store_at{n:nat}{i,e:nat | i < e; e <= n}(
    document: !BidiDocumentOf(n),
    i: int(i),
    level: BidiLevel,
    base: BidiBase,
    paragraph_end: int(e)
):<!wrt> void
fun bidi_document_level_at{n:nat}{i:nat | i < n}(
    document: !BidiDocumentOf(n),
    i: int(i)
):<!wrt> BidiLevel
fun bidi_document_base_at{n:nat}{i:nat | i < n}(
    document: !BidiDocumentOf(n),
    i: int(i)
):<!wrt> BidiBase
(* The end of the paragraph holding scalar i. *)
fun bidi_document_paragraph_end_at{n:nat}{i:nat | i < n}(
    document: !BidiDocumentOf(n),
    i: int(i)
):<!wrt> ParagraphEnd(n)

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
