staload "mem.sats"
staload "foundation/arith.sats"
#include "foundation/units.hats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_bounds.sats"
staload "effect/need.sats"

datatype NormalizationForm =
      NFC
    | NFD
    | NFKC
    | NFKD

datatype DecompositionScope =
      CanonicalScope
    | CompatibilityScope

datatype DecompositionKind =
      NoMapping
    | CanonicalMapping
    | CompatibilityMapping

datatype NormalizationErrorReason =
      NormIoReason
    | NormHeaderReason
    | NormRangesReason
    | NormGraphReason
    | NormSourceReason
    | NormLengthReason
    | NormInternalReason

typedef NormalizationError = @{
    reason = NormalizationErrorReason,
    detail = int
}

(* The header words as read: each is a 32-bit word, so its range is in the type (I32) and a
   comparison gives the index the checks need; the header validator states the rest. *)
typedef NormalizationHeader = @{
    rows = I32,
    mappings = I32,
    pairs = I32,
    expansion = I32,
    depth = I32
}

(* A combining class: 0..255. *)
typedef NormCcc = [c:nat | c <= 255] int(c)

(* One row of the table. Each field carries the range the loader and the draft reader give it:
   ccc is a class, offset and count are naturals below SZ_MAX (the mapping span; offset + count
   fits an int), and depth, canonical and compatibility are NormCount (a length or depth up to the
   expansion cap, or ~1 for a length that overflowed it or a child too deep). cp is a bare
   indexed int: the row of a scalar the table does not list is a leaf row for that very value,
   so no range is claimed (normalization_leaf_info_of takes every int). *)
typedef NormalizationRow = @{
    cp = [v:int] int(v),
    ccc = NormCcc,
    kind = DecompositionKind,
    offset = Sz,
    count = Sz,
    depth = NormCount,
    canonical = NormCount,
    compatibility = NormCount,
    excluded = bool
}

(* Loaded table, in 32-bit words: header (8), r rows (9 words each), m mapping
   words, p pairs (3 words each), then the dense row index of every scalar below
   UNICODE_DENSE_SCALARS. The words are copied once at load into a typed array of w words
   (w covers all of it), so every lookup reads at a proven index and the word read carries
   its 32-bit range in the type. The rows are also decoded into a typed array of r rows (NormRows),
   which the row reads use; the words stay for the binary search and the dense index. *)
stadef norm_body(r:int,m:int,p:int):int = 8 + 9 * r + m + 3 * p
stadef norm_words(r:int,m:int,p:int):int = norm_body(r, m, p) + UNICODE_DENSE_SCALARS

vtypedef NormWords(l:addr,w:int) = arrayptr(I32, l, w)

(* The r rows of the table, decoded once while the structure validator walks them (a row is
   stored only after every check on it passed), in the order of the table. *)
vtypedef NormRows(l:addr,r:int) = arrayptr(NormalizationRow, l, r)

(* The int before the rows is the composition guard: the smallest second scalar of any composition
   pair or Hangul jamo (min with U+1161), found once at load. A pair whose second scalar is below
   it cannot compose, so the search is skipped (most text: every Latin letter pair). *)
datavtype NormalizationData =
    {l,lr:addr}{w,r,m,p:nat | norm_words(r,m,p) <= w; w <= SZ_MAX} NormalizationData of (
        NormWords(l, w),
        int(w),
        NormalizationHeader,
        int(r),
        int(m),
        int(p),
        int,
        NormRows(lr, r)
    )

(* Why a table was not loaded: the step that refused it and the door's reason (the reader's
   for a read error, NormIoReason; IngressMalformed for a table that fails a check). *)
typedef NormalizationLoadError = @{
    reason = NormalizationErrorReason,
    cause = IngressError
}

datavtype NormalizationLoad =
      NormalizationLoaded of NormalizationData
    | NormalizationRejected of NormalizationLoadError

(* The order/composition call order is checked statically, without new assumes. *)
(* The three parallel scalar columns (value, source start, source end) of an
   n-scalar text share one owner: each capacity covers 4n bytes, checked once
   when the columns are allocated, so every loop below n is proven. *)
datavtype ScalarCols(n:int) =
    {a,b,c:nat | 4 * n <= a; 4 * n <= b; 4 * n <= c} ScalarCols(n) of (BufN(a), BufN(b), BufN(c))

(* An expanded text has at most NORMALIZATION_TEXT_BOUND scalars (the expansion cap,
   normalization_bounds.sats), so a walk over it steps without an overflow test. *)
stadef NORMALIZATION_TEXT_BOUND = 268435456

datavtype NormalText(int) =
    {phase:int}{n:nat | n <= NORMALIZATION_TEXT_BOUND} NormalText(phase) of (
        ScalarCols(n),
        int(n),
        [e:nat] int(e)
    )

(* Limit of the per-scalar expansion work (depth * expansion + 1 steps, and the expansion stack)
   a table header may declare: a validation cap that keeps the product inside int. *)
macdef NORMALIZATION_WORK_LIMIT = 268435456

stadef NORMALIZATION_WORK_BOUND = 268435456

macdef NORMALIZATION_MAGIC = 1096110670
macdef NORMALIZATION_VERSION = 180000
macdef NORMALIZATION_HEADER_WORDS = 8
macdef NORMALIZATION_ROW_WORDS = 9
