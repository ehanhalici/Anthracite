staload "mem.sats"
staload "foundation/arith.sats"
#include "foundation/units.hats"
staload "data_text/unicode/unicode_scalar.sats"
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

(* detail is the scalar count of a text that was too long or could not be ordered, 0 otherwise. *)
typedef NormalizationError = @{
    reason = NormalizationErrorReason,
    detail = Nat
}

(* Limit of the per-scalar expansion work (depth * expansion + 1 steps, and the expansion stack)
   a table header may declare: a validation cap that keeps the product inside int. *)
macdef NORMALIZATION_WORK_LIMIT = 268435456

stadef NORMALIZATION_WORK_BOUND = 268435456

(* The longest expansion of a scalar the table's header allows. *)
typedef NormExpansion = [e:int | 3 <= e; e <= NORMALIZATION_WORK_BOUND] int(e)

(* The deepest chain of mappings the header allows. *)
typedef NormDepth = [d:int | 1 <= d; d < NORMALIZATION_WORK_BOUND] int(d)

(* The 32-bit words of a table: header (8), r rows (9 words each), m mapping words, p pairs (3 words
   each). *)
stadef norm_body(r:int,m:int,p:int):int = 8 + 9 * r + m + 3 * p

(* The header of a table of n bytes, parsed once: r rows (at least one), m mapping words and p pairs
   that tile the n bytes exactly, the longest expansion and the deepest chain (their product with
   one more level stays inside NORMALIZATION_WORK_LIMIT). *)
datavtype NormalizationHeaderRead(n:int) =
    | {r,m,p:nat | 0 < r; 4 * norm_body(r,m,p) == n} NormalizationHeaderValid(n) of (
          int(r),
          int(m),
          int(p),
          NormExpansion,
          NormDepth
      )
    | NormalizationHeaderInvalid(n) of ()

(* A combining class: 0..255. *)
typedef NormCcc = [c:nat | c <= 255] int(c)

(* One row of a table of m mapping words. Each field carries the range the loader and the draft
   reader give it: ccc is a class, the mapping span offset .. offset + count - 1 lies inside the m
   words, and depth, canonical and compatibility are NormCount (a length or depth up to the
   expansion cap, or ~1 for a length that overflowed it or a child too deep). *)
typedef NormalizationRowOf(m:int) = [o,c:nat | o + c <= m] @{
    cp = UnicodeScalar,
    ccc = NormCcc,
    kind = DecompositionKind,
    offset = int(o),
    count = int(c),
    depth = NormCount,
    canonical = NormCount,
    compatibility = NormCount,
    excluded = bool
}

(* A row whose span is known to lie inside sizes only: the draft of a table that is being built
   (its reads test the span), and a row that is read for its other fields. *)
typedef NormalizationRow = @{
    cp = UnicodeScalar,
    ccc = NormCcc,
    kind = DecompositionKind,
    offset = Sz,
    count = Sz,
    depth = NormCount,
    canonical = NormCount,
    compatibility = NormCount,
    excluded = bool
}

(* A composition pair: left and right compose to composite. *)
typedef NormalizationPair = @{
    left = UnicodeScalar,
    right = UnicodeScalar,
    composite = UnicodeScalar
}

(* The index of a row of r, ~1 for none. *)
typedef NormRowIx(r:int) = [k:int | ~1 <= k; k < r] int(k)

(* The loaded table: r rows sorted by scalar, m mapping words, p pairs sorted by (left, right), and
   the row index of every scalar below UNICODE_DENSE_SCALARS (a cache of the binary search). The
   file's words are parsed once at load into these typed arrays, so every lookup reads a scalar, a
   span inside the mapping words and a row index inside the rows with no check. guard is the
   smallest second scalar of any composition pair or Hangul jamo (min with U+1161): a pair whose
   second scalar is below it cannot compose, so the search is skipped (most text: every Latin
   letter pair). *)
datavtype NormalizationDataOf(m:int) =
    {r,p:nat | r <= SZ_MAX; m <= SZ_MAX; p <= SZ_MAX}{lr,lm,lp,ld:addr} NormalizationData(m) of (
        arrayptr(NormalizationRowOf(m), lr, r),
        arrayptr(UnicodeScalar, lm, m),
        arrayptr(NormalizationPair, lp, p),
        arrayptr(NormRowIx(r), ld, UNICODE_DENSE_SCALARS),
        NormExpansion,
        int(r),
        int(m),
        int(p),
        UnicodeScalar
    )

vtypedef NormalizationData = [m:nat] NormalizationDataOf(m)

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
datavtype NormalText(int) =
    {phase:int}{n:nat} NormalText(phase) of ScalarTextOf(n)

macdef NORMALIZATION_MAGIC = 1096110670
macdef NORMALIZATION_VERSION = 180000
macdef NORMALIZATION_HEADER_WORDS = 8
macdef NORMALIZATION_ROW_WORDS = 9
