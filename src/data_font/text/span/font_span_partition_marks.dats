#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/text/span/private/font_span_partition.sats"
staload "data_font/native/text/native_text_items_work.sats"

(* Every analysis cluster/item ends strictly past its start: the typed finishes prove it. *)
typedef PartitionPrevious = @{
    started = bool,
    candidate = FontSpanCandidate
}

fun cut(previous: PartitionPrevious, next: FontSpanCandidate): int =
    if previous.started andalso font_span_candidate_same(previous.candidate, next) then
        0
    else
        font_span_candidate_code(next)

(* The clusters from start to the limit of one item: the walk is over the scalars still to cover (limit - start), and
   each cluster ends strictly past its start and inside the limit, so the cut written at the start is a byte of the
   table (start < limit <= n <= c). *)
fun clusters{n,s,L,c:nat | s <= L; L <= n; n <= c; n <= SZ_MAX} .<L-s>. (
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysisOf(n),
    cuts: !BufN(c),
    start: int(s),
    limit: int(L),
    previous: PartitionPrevious
): bool =
    if start >= limit then
        true
    else let
        val finish = font_span_cluster_finish(a, start, limit)
        val item = native_text_item_read_at(a, start, finish)
        val face = font_span_candidate(f, assets, a, item)
        val () = bufn_set(cuts, start, cut(previous, face))
    in
        clusters(f, assets, a, cuts, finish, limit, @{started = true, candidate = face})
    end

(* The items from start to the end of the text (total scalars): each item ends strictly past its start and inside the
   text (the typed finish proves it), so the walk always completes. *)
fun items{n,s,c:nat | s <= n; n <= c; n <= SZ_MAX} .<n-s>. (
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysisOf(n),
    cuts: !BufN(c),
    start: int(s),
    total: int(n)
): bool =
    if start >= total then
        true
    else let
        val finish = native_text_item_finish_at(a, start)
        val initial: PartitionPrevious = @{started = false, candidate = SpanMissingCandidate()}
    in
        if clusters(f, assets, a, cuts, start, finish, initial) then
            items(f, assets, a, cuts, finish, total)
        else
            false
    end

implement font_span_partition_mark(f, assets, a, cuts) =
    items(f, assets, a, cuts, 0, native_text_analysis_count(a))
