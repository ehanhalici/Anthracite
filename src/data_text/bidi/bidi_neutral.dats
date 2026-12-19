#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_sequence.sats"
staload "data_text/bidi/bidi_predicates.sats"
staload "data_text/bidi/bidi_resolution.sats"

fun neutral_end{s:nat | s <= SZ_MAX}{w:nat}{i:nat | i <= s} .<s-i>. (
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    i: int(i)
):<> [j:int | i <= j; j <= s] int(j) =
    if i >= bidi_sequence_count(seq) then
        i
    else if not(bidi_is_neutral(bidi_sequence_class(work, seq, i))) then
        i
    else
        neutral_end(work, seq, i + 1)

(* start is neutral: the group ends strictly after it. *)
fn resolve_group{s:nat | s <= SZ_MAX}{w:nat}{i:nat | i < s}(
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    start: int(i),
    left: BidiClass
):<1> [j:int | i < j; j <= s] int(j) = let
    val finish = neutral_end(work, seq, start + 1)
    val after =
        if finish >= bidi_sequence_count(seq) then
            bidi_sequence_eos(seq)
        else
            bidi_sequence_class(work, seq, finish)
    val right = bidi_numeric_direction(after)
    val direction =
        if bidi_class_is_ltr(left) = bidi_class_is_ltr(right) then
            left
        else
            bidi_level_direction(bidi_sequence_level(seq))
    val () = bidi_sequence_fill(work, seq, start, finish, direction)
in
    finish
end

fun resolve{s:nat | s <= SZ_MAX}{w:nat}{i:nat | i <= s} .<s-i>. (
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    i: int(i),
    left: BidiClass
):<1> void =
    if i >= bidi_sequence_count(seq) then
        ()
    else if bidi_is_neutral(bidi_sequence_class(work, seq, i)) then let
        val next = resolve_group(work, seq, i, left)
    in
        resolve(work, seq, next, bidi_numeric_direction(bidi_sequence_class(work, seq, next - 1)))
    end else
        resolve(work, seq, i + 1, bidi_numeric_direction(bidi_sequence_class(work, seq, i)))

implement bidi_resolve_neutrals(work, seq) = let
    val n = bidi_sequence_count(seq)
in
    resolve(work, seq, 0, bidi_sequence_sos(seq))
end
