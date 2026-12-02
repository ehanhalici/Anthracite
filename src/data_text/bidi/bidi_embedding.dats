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

fn can_push{i:nat}(counts: EmbeddingCountsOf(i)):<> bool =
    counts.overflow_isolates = 0 andalso counts.overflow_embeddings = 0

(* X5: an embedding overflow counts only while no isolate overflowed. *)
fn embedding_overflow{i:nat | i < SZ_MAX}(
    counts: EmbeddingCountsOf(i)
):<> EmbeddingCountsOf(i + 1) =
    if counts.overflow_isolates = 0 then
        @{
            overflow_isolates = counts.overflow_isolates,
            overflow_embeddings = counts.overflow_embeddings + 1,
            valid_isolates = counts.valid_isolates
        }
    else
        counts

fn isolate_overflow{i:nat | i < SZ_MAX}(counts: EmbeddingCountsOf(i)):<> EmbeddingCountsOf(i + 1) =
    @{
        overflow_isolates = counts.overflow_isolates + 1,
        overflow_embeddings = counts.overflow_embeddings,
        valid_isolates = counts.valid_isolates
    }

(* A level above the maximum depth 125 is never pushed (it is the overflow case), so the stack holds BidiDepth. *)
implement bidi_push_embedding{i}(status, counts, dir, override) = let
    val level = bidi_new_level(status, dir)
in
    if level <= 125 then (
        if can_push{i}(counts) then let
            val () = bidi_status_push(status, level, override, EmbeddingEntry())
        in
            counts
        end else
            embedding_overflow{i}(counts)
    ) else
        embedding_overflow{i}(counts)
end

implement bidi_push_isolate{i}(status, counts, dir) = let
    val level = bidi_new_level(status, dir)
in
    if level <= 125 then (
        if can_push{i}(counts) then let
            val () = bidi_status_push(status, level, OverrideNone(), IsolateEntry())
        in
            @{
                overflow_isolates = counts.overflow_isolates,
                overflow_embeddings = counts.overflow_embeddings,
                valid_isolates = counts.valid_isolates + 1
            }
        end else
            isolate_overflow{i}(counts)
    ) else
        isolate_overflow{i}(counts)
end

implement bidi_pop_isolate{i}(status, counts) =
    if counts.overflow_isolates > 0 then
        @{
            overflow_isolates = counts.overflow_isolates - 1,
            overflow_embeddings = counts.overflow_embeddings,
            valid_isolates = counts.valid_isolates
        }
    else if counts.valid_isolates = 0 then
        counts
    else let
        val () = bidi_status_pop_isolate(status)
    in
        @{
            overflow_isolates = 0,
            overflow_embeddings = 0,
            valid_isolates = counts.valid_isolates - 1
        }
    end

implement bidi_pop_embedding{i}(status, counts) =
    if counts.overflow_isolates > 0 then
        counts
    else if counts.overflow_embeddings > 0 then
        @{
            overflow_isolates = 0,
            overflow_embeddings = counts.overflow_embeddings - 1,
            valid_isolates = counts.valid_isolates
        }
    else let
        val () = bidi_status_pop_embedding(status)
    in
        counts
    end
