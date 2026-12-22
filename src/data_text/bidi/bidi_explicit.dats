#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_status.sats"
staload "data_text/bidi/bidi_event.sats"

(* The end of the isolate opened at i: its matching PDI, or the paragraph end. *)
fn isolate_end{w:nat | w <= SZ_MAX}{i:nat | i < w}(
    work: !BidiExplicitOf(w),
    i: int(i)
):<!wrt> [f:nat | f <= w] int(f) = let
    val matching = bidi_match_at(work, i)
in
    if matching < 0 then
        bidi_count(work)
    else
        matching
end

fn isolate_direction{w:nat | w <= SZ_MAX}{i:nat | i < w}(
    work: !BidiExplicitOf(w),
    i: int(i)
):<1> EmbeddingDirection = let
    val level = bidi_first_strong_level(work, i + 1, isolate_end(work, i))
in
    if level = 0 then EmbedLeft() else EmbedRight()
end

fn apply_override{w:nat | w <= SZ_MAX}{i:nat | i < w}(
    work: !BidiExplicitOf(w),
    status: &BidiStatus >> _,
    i: int(i)
):<1> void = bidi_set_class_at(work, i, bidi_override_class(status, bidi_original_at(work, i)))

fn close_isolate{w:nat | w <= SZ_MAX}{i:nat | i < w}(
    work: !BidiExplicitOf(w),
    status: &BidiStatus >> _,
    counts: EmbeddingCountsOf(i),
    i: int(i)
):<1> EmbeddingCountsOf(i + 1) = let
    val next = bidi_pop_isolate{i}(status, counts)
    val () = bidi_set_level_at(work, i, bidi_status_level(status))
    val () = apply_override(work, status, i)
in
    next
end

fn explicit_command{w:nat | w <= SZ_MAX}{i:nat | i < w}(
    work: !BidiExplicitOf(w),
    status: &BidiStatus >> _,
    counts: EmbeddingCountsOf(i),
    i: int(i),
    base: BidiBase
):<1> EmbeddingCountsOf(i + 1) =
    case+ bidi_event_of(bidi_original_at(work, i)) of
    | EmbedL() => bidi_push_embedding{i}(status, counts, EmbedLeft(), OverrideNone())
    | EmbedR() => bidi_push_embedding{i}(status, counts, EmbedRight(), OverrideNone())
    | OverrideL() => bidi_push_embedding{i}(status, counts, EmbedLeft(), OverrideLeft())
    | OverrideR() => bidi_push_embedding{i}(status, counts, EmbedRight(), OverrideRight())
    | IsolateL() => let
            val () = apply_override(work, status, i)
        in
            bidi_push_isolate{i}(status, counts, EmbedLeft())
        end
    | IsolateR() => let
            val () = apply_override(work, status, i)
        in
            bidi_push_isolate{i}(status, counts, EmbedRight())
        end
    | IsolateAuto() => let
            val () = apply_override(work, status, i)
        in
            bidi_push_isolate{i}(status, counts, isolate_direction(work, i))
        end
    | EndIsolate() => close_isolate(work, status, counts, i)
    | EndEmbedding() => bidi_pop_embedding{i}(status, counts)
    | RemovedBoundary() => counts
    | EndParagraph() => let
            val () = bidi_set_level_at(work, i, base)
        in
            counts
        end
    | OrdinaryCharacter() => let
            val () = apply_override(work, status, i)
        in
            counts
        end

fun apply_all{w:nat | w <= SZ_MAX}{m,i:nat | i + m <= w} .<m>. (
    m: int(m),
    work: !BidiExplicitOf(w),
    status: &BidiStatus >> _,
    counts: EmbeddingCountsOf(i),
    i: int(i),
    base: BidiBase
):<1> void =
    if m = 0 then
        ()
    else let
        val () = bidi_set_level_at(work, i, bidi_status_level(status))
        val next = explicit_command(work, status, counts, i, base)
    in
        apply_all(m - 1, work, status, next, i + 1, base)
    end

implement bidi_explicit_levels(work, base) = let
    var status: BidiStatus = bidi_status_make(base)
    val counts = @{overflow_isolates = 0, overflow_embeddings = 0, valid_isolates = 0}
    val () = apply_all(bidi_count(work), work, status, counts, 0, base)
in
    bidi_status_dispose(status)
end
