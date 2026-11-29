#include "data_font/text/span/font_span_internal.hats"
staload "data_font/text/span/private/font_span_partition.sats"
staload "data_font/native/text/native_text_items_work.sats"

(* Every analysis cluster/item must end strictly past its start; a step that does not advance is reported as false. *)
typedef PartitionPrevious = @{
    started = bool,
    candidate = FontSpanCandidate
}

fun cut(previous: PartitionPrevious, next: FontSpanCandidate): int =
    if previous.started andalso font_span_candidate_same(previous.candidate, next) then
        0
    else
        font_span_candidate_code(next)

(* left counts the items still to cover; each cluster or item ends strictly past
   its start, so a step that does not advance is a broken analysis. *)
(* A cluster start comes from the analysis: parsed once against the cut table; one past it is a broken analysis (false). *)
fun cut_put{c:nat}(cuts: !BufN(c), at: int, code: int): bool = let
    val s = airlock_int(at)
in
    if s >= 0 then (
        if s < bufn_capacity(cuts) then let
            val () = bufn_set(cuts, s, code)
        in
            true
        end else
            false
    ) else
        false
end

fun clusters{k,c:nat} .<k>. (
    left: int(k),
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    cuts: !BufN(c),
    start: int,
    limit: int,
    previous: PartitionPrevious
): bool =
    if left = 0 then
        true
    else let
        val finish = font_span_cluster_finish(a, start, limit)
        val @(read, item) = native_text_item_read(a, start, finish)
    in
        if not(read) then
            false
        else let
            val face = font_span_candidate(f, assets, a, item)
            val placed = cut_put(cuts, start, cut(previous, face))
        in
            if not(placed) then
                false
            else if ile(finish, start) then
                false
            else let
                val step = airlock_pos(isub(finish, start))
            in
                if step < left then
                    clusters(
                        left - step,
                        f,
                        assets,
                        a,
                        cuts,
                        finish,
                        limit,
                        @{started = true, candidate = face}
                    )
                else
                    true
            end
        end
    end

fun items{k,c:nat} .<k>. (
    left: int(k),
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    cuts: !BufN(c),
    start: int
): bool =
    if left = 0 then
        true
    else let
        val finish = native_text_item_finish(a, start)
        val initial: PartitionPrevious = @{started = false, candidate = SpanMissingCandidate()}
        val width = airlock_int(isub(finish, start))
        val ok =
            if width >= 0 then
                clusters(width, f, assets, a, cuts, start, finish, initial)
            else let
                val () = println!(
                    "event=font_span_partition_mark status=rejected reason=item_ends_before_start"
                )
            in
                false
            end
    in
        if ok then (
            if ile(finish, start) then
                false
            else let
                val step = airlock_pos(isub(finish, start))
            in
                if step < left then
                    items(left - step, f, assets, a, cuts, finish)
                else
                    true
            end
        ) else
            false
    end

implement font_span_partition_mark(f, assets, a, cuts) =
    items(native_text_analysis_count(a), f, assets, a, cuts, 0)
