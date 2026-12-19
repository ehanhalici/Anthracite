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

fun latin{s:nat | s <= SZ_MAX}{w:nat}{m,i:nat | i + m <= s} .<m>. (
    m: int(m),
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    i: int(i),
    strong: BidiClass
):<!wrt> void =
    if m = 0 then
        ()
    else let
        val kind = bidi_sequence_class(work, seq, i)
        val next =
            if bidi_class_is_strong(kind) then
                kind
            else
                strong
        val () =
            if bidi_is_en(kind) andalso bidi_class_is_ltr(strong) then
                bidi_sequence_set(work, seq, i, BL())
            else
                ()
    in
        latin(m - 1, work, seq, i + 1, next)
    end

implement bidi_weak_latin(work, seq) = let
    val n = bidi_sequence_count(seq)
in
    latin(n, work, seq, 0, bidi_sequence_sos(seq))
end
