staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"

datatype BidiClass =
    | BL
    | BR
    | BAL
    | BEN
    | BES
    | BET
    | BAN
    | BCS
    | BB
    | BS
    | BWS
    | BON
    | BLRE
    | BLRO
    | BRLE
    | BRLO
    | BPDF
    | BNSM
    | BBN
    | BFSI
    | BLRI
    | BRLI
    | BPDI

datatype ParagraphDirection =
      AutoLtr
    | AutoRtl
    | ForceLtr
    | ForceRtl

(* Codepoints remain in the borrowed ScalarText. The work buffer owns only
   original/working properties, levels and matched-isolate source indices. *)
(* n scalars of a paragraph: the original and working property columns are typed columns of n class
   bytes, and the levels hold n bytes, checked once when the work is made. The matched-isolate
   column is a typed column of n entries: each is ~1 (none) or a position below
   n, validated where it is written, so a read needs no check. *)
typedef PosOf(n:int) = [k:int | ~1 <= k; k < n] int(k)
(* An embedding level as stored: the level columns are bytes or checked words, so below 256. *)
typedef BidiLevel = [l:nat | l < 256] int(l)
(* The paragraph (base) level: 0 or 1. *)
typedef BidiBase = [l:nat | l <= 1] int(l)
(* The level of a directional status entry: at most the maximum explicit depth 125. *)
typedef BidiDepth = [l:nat | l <= 125] int(l)

(* A class code, and a class as the property columns store it: one byte whose code is in its type. *)
typedef BidiClassCode = PropertyValue(2)
typedef BidiClassByte = [c:nat | PROPERTY_VALUE(2,c)] char(c)

(* The scalars are a size (n <= SZ_MAX, the bound of the byte columns), and the work's first
   scalar plus n is one too (the text's columns hold 4 bytes per scalar), so a position plus one
   and a source index fit an int. *)
datavtype BidiWorkOf(n:int) =
    {c:nat | n <= c; n <= SZ_MAX} BidiWork(n) of (
        arrayptr(BidiClassByte, n),
        arrayptr(BidiClassByte, n),
        BufN(c),
        arrayptr(PosOf(n), n),
        int(n),
        [s:nat | s + n <= SZ_MAX] int(s)
    )

vtypedef BidiWork = [n:nat] BidiWorkOf(n)

fun bidi_class_of(code: BidiClassCode):<> BidiClass
fun bidi_class_byte(kind: BidiClass):<> BidiClassByte
fun bidi_class_code(kind: BidiClass):<> BidiClassCode
fun bidi_class_is_strong(kind: BidiClass):<> bool
fun bidi_class_is_ltr(kind: BidiClass):<> bool
fun bidi_class_is_isolate(kind: BidiClass):<> bool
fun bidi_class_is_pdi(kind: BidiClass):<> bool
fun bidi_class_is_removed(kind: BidiClass):<> bool

(* The work of a whole text. *)
fun bidi_make(map: !PropertyMap(2), text: !ScalarText):<1> BidiWork

(* The work of the scalars start <= i < finish; WorkRejected unless
   0 <= start <= finish <= the scalar count. *)
datavtype BidiWorkMade(n:int) =
      {n:nat} WorkMade(n) of BidiWorkOf(n)
    | WorkRejected(n) of ()

(* The work of the scalars start <= i < finish when the caller has proven the span inside the text. *)
fun bidi_make_span{k:nat}{s,f:nat | s <= f; f <= k}(
    map: !PropertyMap(2),
    text: !ScalarTextOf(k),
    start: int(s),
    finish: int(f)
):<1> BidiWorkOf(f - s)
fn bidi_count{n:nat}(work: !BidiWorkOf(n)):<> [n <= SZ_MAX] int(n)
(* The scalar index in the whole text of position i of the work (the work's first scalar plus i). *)
fun bidi_source_index{n,i:nat | i < n}(
    work: !BidiWorkOf(n),
    i: int(i)
):<> [s:nat | s < SZ_MAX] int(s)
(* Accessors at a position proven below n: no run-time check. *)
fun bidi_original_at{n:nat}{i:nat | i < n}(work: !BidiWorkOf(n), i: int(i)):<> BidiClass
fun bidi_current_at{n:nat}{i:nat | i < n}(work: !BidiWorkOf(n), i: int(i)):<> BidiClass
fun bidi_set_class_at{n:nat}{i:nat | i < n}(
    work: !BidiWorkOf(n),
    i: int(i),
    kind: BidiClass
):<!wrt> void
fun bidi_level_at{n:nat}{i:nat | i < n}(work: !BidiWorkOf(n), i: int(i)):<!wrt> BidiLevel
fun bidi_set_level_at{n:nat}{i:nat | i < n}(
    work: !BidiWorkOf(n),
    i: int(i),
    level: BidiLevel
):<!wrt> void
(* I1 and I2: the level at i rises by 0, 1 or 2. *)
fun bidi_raise_level_at{n:nat}{i:nat | i < n}(
    work: !BidiWorkOf(n),
    i: int(i),
    by: [k:nat | k <= 2] int(k)
):<!wrt> void
fun bidi_match_at{n:nat}{i:nat | i < n}(work: !BidiWorkOf(n), i: int(i)):<!wrt> PosOf(n)
fun bidi_set_match_at{n:nat}{l,r:nat | l < n; r < n}(
    work: !BidiWorkOf(n),
    left: int(l),
    right: int(r)
):<!wrt> void
fun bidi_dispose(work: BidiWork):<1> void
fun bidi_match_isolates{n:nat}(work: !BidiWorkOf(n)):<1> void
fun bidi_paragraph_level{n:nat}(work: !BidiWorkOf(n), direction: ParagraphDirection):<1> BidiBase
fun bidi_first_strong_level{n,f,s:nat | f <= n}(
    work: !BidiWorkOf(n),
    start: int(s),
    finish: int(f)
):<1> BidiBase
