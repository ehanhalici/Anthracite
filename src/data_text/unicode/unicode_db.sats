staload "data_text/source/text_source.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_scalar.sats"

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

(* The loaded table, parsed once (unicode_load): n ranges, sorted and contiguous from 0, each with
   its first and last scalar and its packed properties (bits 0..3 the grapheme class 0..13, bits 4..5
   the conjunct class, bit 6 pictographic), and the packed value of every scalar below
   UNICODE_DENSE_SCALARS. The ranges are in the element types, so a lookup reads them back with
   no check. *)
typedef UnicodePacked = [p:nat | p < 128] int(p)

datavtype UnicodeDb =
    {n:pos | n <= SZ_MAX}{ls,lf,lp,ld:addr} UnicodeDb of (
        arrayptr(UnicodeScalar, ls, n),
        arrayptr(UnicodeScalar, lf, n),
        arrayptr(UnicodePacked, lp, n),
        arrayptr(UnicodePacked, ld, UNICODE_DENSE_SCALARS),
        int(n)
    )

datavtype UnicodeLoad =
      UnicodeLoaded of UnicodeDb
    | UnicodeDataError of ()

fun unicode_load(input: TextFileResult):<1> UnicodeLoad
fun unicode_dispose(db: UnicodeDb):<1> void
fun unicode_grapheme(db: !UnicodeDb, cp: UnicodeScalar):<1> GraphemeClass
fun unicode_conjunct(db: !UnicodeDb, cp: UnicodeScalar):<1> ConjunctClass
fun unicode_pictographic(db: !UnicodeDb, cp: UnicodeScalar):<1> bool
(* The class field of a packed value: 0..13, checked at load (0 is GOther). *)
fun grapheme_class_of(code: natLt(16)):<> GraphemeClass
fun conjunct_class_of(code: natLt(4)):<> ConjunctClass
(* Contract check: dense entries equal the binary search for every dense scalar. *)
fun unicode_properties_dense_match(db: !UnicodeDb):<1> bool
