#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_sequence.sats"

implement bidi_sequence_count(seq) = let
    val+ BidiSequence(indices, c, n, sos, eos, level) = seq
in
    n
end

implement bidi_sequence_index{w,n}{i}(seq, i) = let
    val+ BidiSequence(indices, c, cnt, sos, eos, level) = seq
in
    arrayptr_get_at_gint<Ix(w)>(indices, i)
end

implement bidi_sequence_sos(seq) = let
    val+ BidiSequence(indices, c, n, sos, eos, level) = seq
in
    sos
end

implement bidi_sequence_eos(seq) = let
    val+ BidiSequence(indices, c, n, sos, eos, level) = seq
in
    eos
end

implement bidi_sequence_level(seq) = let
    val+ BidiSequence(indices, c, n, sos, eos, level) = seq
in
    level
end

implement bidi_sequence_class(work, seq, i) = bidi_current_at(work, bidi_sequence_index(seq, i))

implement bidi_sequence_set(work, seq, i, kind) =
    bidi_set_class_at(work, bidi_sequence_index(seq, i), kind)

implement bidi_sequence_dispose(seq) = let
    val+ ~BidiSequence(indices, c, n, sos, eos, level) = seq
in
    mem_array_free(indices, i2sz(c))
end

fun fill{w:nat}{s:nat | s <= SZ_MAX}{m,i:nat | i + m <= s} .<m>. (
    m: int(m),
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    i: int(i),
    kind: BidiClass
):<!wrt> void =
    if m = 0 then
        ()
    else let
        val () = bidi_sequence_set(work, seq, i, kind)
    in
        fill(m - 1, work, seq, i + 1, kind)
    end

implement bidi_sequence_fill(work, seq, start, finish, kind) = let
    val n = bidi_sequence_count(seq)
in
    fill(finish - start, work, seq, start, kind)
end
