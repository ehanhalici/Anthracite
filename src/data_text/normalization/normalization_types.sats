staload "mem.sats"
#include "foundation/units.hats"
staload "data_text/utf8/utf8.sats"

datatype NormalizationForm = NFC | NFD | NFKC | NFKD
datatype DecompositionScope = CanonicalScope | CompatibilityScope
datatype DecompositionKind = NoMapping | CanonicalMapping | CompatibilityMapping
datatype NormalizationErrorReason = NormIoReason | NormHeaderReason | NormRangesReason | NormGraphReason | NormSourceReason | NormLengthReason
typedef NormalizationError = @{reason=NormalizationErrorReason, detail=int}

typedef NormalizationHeader = @{rows=int, mappings=int, pairs=int, expansion=int, depth=int}
typedef NormalizationRow = @{
  cp=int, ccc=int, kind=DecompositionKind, offset=int, count=int,
  depth=int, canonical=int, compatibility=int, excluded=bool
}
(* Loaded table, in 32-bit words: header (8), r rows (9 words each), m mapping
   words, p pairs (3 words each), then the dense row index of every scalar below
   UNICODE_DENSE_SCALARS. The capacity c covers all of it, checked once at load,
   so every lookup reads at a proven word offset. *)
stadef norm_body(r:int, m:int, p:int): int = 8 + 9*r + m + 3*p
stadef norm_words(r:int, m:int, p:int): int = norm_body(r,m,p) + UNICODE_DENSE_SCALARS
datavtype NormalizationData = {c,r,m,p:nat | 4*norm_words(r,m,p) <= c}
  NormalizationData of (BufN(c), NormalizationHeader, int(r), int(m), int(p))
datavtype NormalizationLoad = NormalizationLoaded of NormalizationData | NormalizationRejected of NormalizationError
(* The order/composition call order is checked statically, without new assumes. *)
datavtype NormalText(int) = {phase:int} NormalText(phase) of (Buf, Buf, Buf, int, int)

macdef NORMALIZATION_MAGIC = 1096110670
macdef NORMALIZATION_VERSION = 180000
macdef NORMALIZATION_HEADER_WORDS = 8
macdef NORMALIZATION_ROW_WORDS = 9
