#include "data_font/text/span/font_span_internal.hats"
staload "data_font/text/span/private/font_span_partition.sats"

fun boundary{c,k,i:nat | i + k <= c} .<k>. (
    left: int(k),
    a: !NativeTextAnalysisOf(c),
    index: int(i)
): int =
    if left = 0 then
        index
    else if native_text_analysis_grapheme_at(a, index) then
        index
    else
        boundary(left - 1, a, index + 1)

(* A start with no room before the limit has no cluster: the finish is the start itself, which the caller reports as a
   broken analysis (a finish that does not advance). *)
implement font_span_cluster_finish(a, start, limit) = let
    val s = airlock_int(start)
    val l = airlock_int(limit)
    val count = native_text_analysis_count(a)
in
    if s < 0 then
        start
    else if l <= s then
        start
    else if l > count then
        start
    else
        boundary(l - (s + 1), a, s + 1)
end
