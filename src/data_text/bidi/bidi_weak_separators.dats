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
staload "data_text/bidi/bidi_weak.sats"

fn adjacent{s:nat | s <= SZ_MAX}{w:nat}{i:int}(
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    i: int(i)
):<> BidiClass =
    if i < 0 then
        bidi_sequence_sos(seq)
    else if i >= bidi_sequence_count(seq) then
        bidi_sequence_eos(seq)
    else
        bidi_sequence_class(work, seq, i)

fn separator_type(kind: BidiClass, left: BidiClass, right: BidiClass):<> BidiClass =
    if not(bidi_is_separator(kind)) then
        kind
    else if bidi_is_en(left) andalso bidi_is_en(right) then
        BEN()
    else if bidi_is_cs(kind) andalso bidi_is_an(left) andalso bidi_is_an(right) then
        BAN()
    else
        kind

fun separators{s:nat | s <= SZ_MAX}{w:nat}{m,i:nat | i + m <= s} .<m>. (
    m: int(m),
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    i: int(i)
):<!wrt> void =
    if m = 0 then
        ()
    else let
        val kind = bidi_sequence_class(work, seq, i)
        val next = separator_type(kind, adjacent(work, seq, i - 1), adjacent(work, seq, i + 1))
        val () = bidi_sequence_set(work, seq, i, next)
    in
        separators(m - 1, work, seq, i + 1)
    end

fun terminator_end{s:nat | s <= SZ_MAX}{w:nat}{i:nat | i <= s} .<s-i>. (
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    i: int(i)
):<> [j:int | i <= j; j <= s] int(j) =
    if i >= bidi_sequence_count(seq) then
        i
    else if not(bidi_is_et(bidi_sequence_class(work, seq, i))) then
        i
    else
        terminator_end(work, seq, i + 1)

(* start is a terminator: the group ends strictly after it. *)
fn resolve_group{s:nat | s <= SZ_MAX}{w:nat}{i:nat | i < s}(
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    start: int(i)
):<1> [j:int | i < j; j <= s] int(j) = let
    val finish = terminator_end(work, seq, start + 1)
    val joins =
        bidi_is_en(adjacent(work, seq, start - 1)) orelse bidi_is_en(adjacent(work, seq, finish))
    val () =
        if joins then
            bidi_sequence_fill(work, seq, start, finish, BEN())
        else
            ()
in
    finish
end

fun terminators{s:nat | s <= SZ_MAX}{w:nat}{i:nat | i <= s} .<s-i>. (
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    i: int(i)
):<1> void =
    if i >= bidi_sequence_count(seq) then
        ()
    else if bidi_is_et(bidi_sequence_class(work, seq, i)) then
        terminators(work, seq, resolve_group(work, seq, i))
    else
        terminators(work, seq, i + 1)

fun remaining{s:nat | s <= SZ_MAX}{w:nat}{m,i:nat | i + m <= s} .<m>. (
    m: int(m),
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    i: int(i)
):<!wrt> void =
    if m = 0 then
        ()
    else let
        val kind = bidi_sequence_class(work, seq, i)
        val () =
            if bidi_is_separator(kind) orelse bidi_is_et(kind) then
                bidi_sequence_set(work, seq, i, BON())
            else
                ()
    in
        remaining(m - 1, work, seq, i + 1)
    end

implement bidi_weak_numbers(work, seq) = let
    val n = bidi_sequence_count(seq)
    val () = separators(n, work, seq, 0)
    val () = terminators(work, seq, 0)
in
    remaining(n, work, seq, 0)
end
