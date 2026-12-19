#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/text/span/private/font_span_partition.sats"

fun boundary{c,k,i:nat | i + k <= c; c <= SZ_MAX} .<k>. (
    left: int(k),
    a: !NativeTextAnalysisOf(c),
    index: int(i)
):<1> [f:int | i <= f; f <= i + k] int(f) =
    if left = 0 then
        index
    else if native_text_analysis_grapheme_at(a, index) then
        index
    else
        boundary(left - 1, a, index + 1)

(* The scalar at start is inside the limit, so the cluster holds at least that scalar: the search for the next boundary
   begins one scalar later and ends at the limit at the latest (the end of the text is always a boundary). *)
implement font_span_cluster_finish(a, start, limit) = boundary(limit - (start + 1), a, start + 1)
