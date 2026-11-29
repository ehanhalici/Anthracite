staload "data_text/source/text_source.sats"
staload "mem.sats"

datatype GraphemeClass =
    | GOther
    | GCR
    | GLF
    | GControl
    | GExtend
    | GZWJ
    | GRegional
    | GPrepend
    | GSpacing
    | GL
    | GV
    | GT
    | GLV
    | GLVT

datatype ConjunctClass =
      InNone
    | InConsonant
    | InExtend
    | InLinker

#include "foundation/units.hats"

(* Header (3 words), n ranges (3 words), dense array; capacity c covers it. *)
datavtype UnicodeDb =
    {c,n:nat | 12 + 12 * n + 4 * UNICODE_DENSE_SCALARS <= c} UnicodeDb of (BufN(c), int(n))

datavtype UnicodeLoad =
      UnicodeLoaded of UnicodeDb
    | UnicodeDataError of ()

fun unicode_load(input: TextFileResult): UnicodeLoad
fun unicode_dispose(db: UnicodeDb): void
fun unicode_grapheme(db: !UnicodeDb, cp: int): GraphemeClass
fun unicode_conjunct(db: !UnicodeDb, cp: int): ConjunctClass
fun unicode_pictographic(db: !UnicodeDb, cp: int): bool
fun grapheme_class_of(code: int): GraphemeClass
fun conjunct_class_of(code: int): ConjunctClass
(* Contract check: dense entries equal the binary search for every dense scalar. *)
fun unicode_properties_dense_match(db: !UnicodeDb): bool
