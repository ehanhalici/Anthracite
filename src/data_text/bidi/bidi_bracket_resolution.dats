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
staload "data_text/utf8/utf8.sats"
staload "data_text/bidi/bidi_sequence.sats"
staload "data_text/bidi/bidi_predicates.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "data_text/bidi/bidi_bracket_pairs.sats"

typedef EnclosedDirections = @{
    left = bool,
    right = bool
}

fun enclosed{s:nat | s <= SZ_MAX}{w:nat}{m,i:nat | i + m <= s} .<m>. (
    m: int(m),
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    i: int(i),
    state: EnclosedDirections
):<> EnclosedDirections =
    if m = 0 then
        state
    else let
        val kind = bidi_numeric_direction(bidi_sequence_class(work, seq, i))
        val left = bidi_class_is_ltr(kind)
        val right = bidi_class_is_strong(kind) andalso not(left)
        val next = @{left = state.left orelse left, right = state.right orelse right}
    in
        enclosed(m - 1, work, seq, i + 1, next)
    end

(* Scans positions i-1 down to 0; the remaining prefix length i is the metric. *)
fun preceding{s:nat | s <= SZ_MAX}{w:nat}{i:nat | i <= s} .<i>. (
    i: int(i),
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w)
):<> BidiClass =
    if i = 0 then
        bidi_sequence_sos(seq)
    else let
        val kind = bidi_numeric_direction(bidi_sequence_class(work, seq, i - 1))
    in
        if bidi_class_is_strong(kind) then
            kind
        else
            preceding(i - 1, work, seq)
    end

fn pair_direction{s:nat | s <= SZ_MAX}{w:nat}{o,c:nat | o < c; c < s}(
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    opening: int(o),
    closing: int(c)
):<> BidiClass = let
    val directions =
        enclosed(closing - opening - 1, work, seq, opening + 1, @{left = false, right = false})
    val embedding = bidi_level_direction(bidi_sequence_level(seq))
    val matching =
        if bidi_class_is_ltr(embedding) then
            directions.left
        else
            directions.right
in
    if matching then
        embedding
    else if not(directions.left orelse directions.right) then
        BON()
    else
        preceding(opening, work, seq)
end

fun marks{s:nat | s <= SZ_MAX}{w:nat}{m,i:nat | i + m <= s} .<m>. (
    m: int(m),
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    i: int(i),
    direction: BidiClass
):<!wrt> void =
    if m = 0 then
        ()
    else let
        val original = bidi_original_at(work, bidi_sequence_index(seq, i))
    in
        if not(bidi_is_nsm(original)) then
            ()
        else let
            val () = bidi_sequence_set(work, seq, i, direction)
        in
            marks(m - 1, work, seq, i + 1, direction)
        end
    end

fn set_bracket{s:nat | s <= SZ_MAX}{w:nat}{i:nat | i < s}(
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    i: int(i),
    direction: BidiClass
):<!wrt> void = let
    val () = bidi_sequence_set(work, seq, i, direction)
in
    marks(bidi_sequence_count(seq) - (i + 1), work, seq, i + 1, direction)
end

fn resolve_pair{s:nat | s <= SZ_MAX}{w:nat}{o,c:nat | o < c; c < s}(
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    opening: int(o),
    closing: int(c)
):<!wrt> void = let
    val direction = pair_direction(work, seq, opening, closing)
in
    if not(bidi_class_is_strong(direction)) then
        ()
    else let
        val () = set_bracket(work, seq, opening, direction)
    in
        set_bracket(work, seq, closing, direction)
    end
end

(* A stored closing position is a position of the sequence by its type; false when it is not a
   later one than its opening (the pairing writes each closing after its opening). *)
fun resolve{s:nat | s <= SZ_MAX}{w:nat}{m,i:nat | i + m <= s} .<m>. (
    m: int(m),
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    pairs: !arrayptr(PosOf(s), s),
    i: int(i)
):<!wrt> bool =
    if m = 0 then
        true
    else let
        val closing = arrayptr_get_at_gint<PosOf(s)>(pairs, i)
    in
        if closing < 0 then
            resolve(m - 1, work, seq, pairs, i + 1)
        else if closing <= i then
            false
        else let
            val () = resolve_pair(work, seq, i, closing)
        in
            resolve(m - 1, work, seq, pairs, i + 1)
        end
    end

implement bidi_resolve_brackets(data, text, work, seq) = let
    val n = bidi_sequence_count(seq)
    val pairs = bidi_bracket_pairs(data, text, work, seq)
    val ok = resolve(n, work, seq, pairs, 0)
    val () = mem_array_free(pairs, i2sz(n))
in
    ok
end
