staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"

datatype BidiClass =
  | BL | BR | BAL | BEN | BES | BET | BAN | BCS | BB | BS | BWS | BON
  | BLRE | BLRO | BRLE | BRLO | BPDF | BNSM | BBN | BFSI | BLRI | BRLI | BPDI
datatype ParagraphDirection = AutoLtr | AutoRtl | ForceLtr | ForceRtl

(* Codepoints remain in the borrowed ScalarText. The work buffer owns only
   original/working properties, levels and matched-isolate source indices. *)
(* n scalars of a paragraph: the original and working property columns and the
   levels hold n bytes, the matched-isolate column 4*n bytes, all checked once
   when the work is made; the accessors test their index against n, then read
   and write at the proven position. *)
datavtype BidiWorkOf(n:int) = {a,b,c,m:nat | n <= a; n <= b; n <= c; 4*n <= m}
  BidiWork(n) of (BufN(a), BufN(b), BufN(c), BufN(m), int(n), int)
vtypedef BidiWork = [n:nat] BidiWorkOf(n)
fun bidi_class_of(code: int): BidiClass
fun bidi_class_code(kind: BidiClass): int
fun bidi_direction_of(code: int): ParagraphDirection
fun bidi_class_is_strong(kind: BidiClass): bool
fun bidi_class_is_ltr(kind: BidiClass): bool
fun bidi_class_is_isolate(kind: BidiClass): bool
fun bidi_class_is_pdi(kind: BidiClass): bool
fun bidi_class_is_removed(kind: BidiClass): bool

fun bidi_make(map: !PropertyMap(2), text: !ScalarText): BidiWork
fun bidi_make_range(map: !PropertyMap(2), text: !ScalarText, start: int, finish: int): BidiWork
fun bidi_count{n:nat}(work: !BidiWorkOf(n)): int
fun bidi_source_index{n:nat}(work: !BidiWorkOf(n), i: int): int
fun bidi_original{n:nat}(work: !BidiWorkOf(n), i: int): BidiClass
fun bidi_current{n:nat}(work: !BidiWorkOf(n), i: int): BidiClass
fun bidi_set_class{n:nat}(work: !BidiWorkOf(n), i: int, kind: BidiClass): void
fun bidi_level{n:nat}(work: !BidiWorkOf(n), i: int): int
fun bidi_set_level{n:nat}(work: !BidiWorkOf(n), i: int, level: int): void
fun bidi_match{n:nat}(work: !BidiWorkOf(n), i: int): int
fun bidi_set_match{n:nat}(work: !BidiWorkOf(n), left: int, right: int): void
fun bidi_dispose(work: BidiWork): void
fun bidi_match_isolates(work: !BidiWork): void
fun bidi_paragraph_level(work: !BidiWork, direction: ParagraphDirection): int
fun bidi_first_strong_level(work: !BidiWork, start: int, finish: int): int
