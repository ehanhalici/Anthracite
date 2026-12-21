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
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/bidi/bidi_sequence.sats"
staload "data_text/bidi/bidi_predicates.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "data_text/bidi/bidi_bracket_pairs.sats"

(* BD16: the open-bracket stack holds at most 63 entries, each the canonical closing scalar the
   opening bracket waits for and the opening's position in the sequence (typed, so a matched
   pair is written at a proven slot). *)
stadef BRACKET_STACK = 63

typedef StackSlot(s:int) = @{
    closer = UnicodeScalar,
    at = Ix(s)
}

typedef PairState(d:int) = @{
    depth = int(d),
    valid = bool
}

typedef PairStep = [d:nat | d <= BRACKET_STACK] PairState(d)

fun clear_pairs{s,m,i:nat | i + m <= s; s <= SZ_MAX} .<m>. (
    m: int(m),
    pairs: !arrayptr(PosOf(s), s),
    i: int(i)
):<!wrt> void =
    if m = 0 then
        ()
    else let
        val none: PosOf(s) = ~1
        val () = arrayptr_set_at_gint<PosOf(s)>(pairs, i, none)
    in
        clear_pairs(m - 1, pairs, i + 1)
    end

(* Entries m-1 down to 0 remain; the entry count m is the metric. *)
fun find_close{s:nat}{m:nat | m <= BRACKET_STACK} .<m>. (
    m: int(m),
    stack: !arrayptr(StackSlot(s), BRACKET_STACK),
    cp: UnicodeScalar
):<> [at:int | ~1 <= at; at < m] int(at) =
    if m = 0 then
        ~1
    else if (arrayptr_get_at_gint<StackSlot(s)>(stack, m - 1)).closer = cp then
        m - 1
    else
        find_close{s}(m - 1, stack, cp)

fn push_open{s:nat}{d:nat | d <= BRACKET_STACK}{i:nat | i < s}(
    stack: !arrayptr(StackSlot(s), BRACKET_STACK),
    info: BracketInfo,
    i: int(i),
    depth: int(d)
):<1> PairStep =
    if depth = 63 then
        @{depth = depth, valid = false}
    else let
        val slot: StackSlot(s) = @{closer = bidi_bracket_canonical(info.paired), at = i}
        val () = arrayptr_set_at_gint<StackSlot(s)>(stack, depth, slot)
    in
        @{depth = depth + 1, valid = true}
    end

fn close_pair{s:nat}{d:nat | d <= BRACKET_STACK}{i:nat | i < s}(
    stack: !arrayptr(StackSlot(s), BRACKET_STACK),
    pairs: !arrayptr(PosOf(s), s),
    cp: UnicodeScalar,
    i: int(i),
    depth: int(d)
):<1> PairStep = let
    val at = find_close{s}(depth, stack, bidi_bracket_canonical(cp))
in
    if at < 0 then
        @{depth = depth, valid = true}
    else let
        val opening = (arrayptr_get_at_gint<StackSlot(s)>(stack, at)).at
        val closing: PosOf(s) = i
        val () = arrayptr_set_at_gint<PosOf(s)>(pairs, opening, closing)
    in
        @{depth = at, valid = true}
    end
end

fn step{s:nat}{d:nat | d <= BRACKET_STACK}{i:nat | i < s}(
    stack: !arrayptr(StackSlot(s), BRACKET_STACK),
    pairs: !arrayptr(PosOf(s), s),
    info: BracketInfo,
    cp: UnicodeScalar,
    i: int(i),
    depth: int(d)
):<1> PairStep =
    case+ info.kind of
    | NoBracket() => @{depth = depth, valid = true}
    | OpenBracket() => push_open{s}(stack, info, i, depth)
    | CloseBracket() => close_pair{s}(stack, pairs, cp, i, depth)

fn pair_one{s:nat}{w:nat}{i:nat | i < s}{d:nat | d <= BRACKET_STACK}(
    data: !BidiBrackets,
    text: !ScalarText,
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    stack: !arrayptr(StackSlot(s), BRACKET_STACK),
    pairs: !arrayptr(PosOf(s), s),
    i: int(i),
    depth: int(d)
):<1> PairStep =
    if not(bidi_is_other(bidi_sequence_class(work, seq, i))) then
        @{depth = depth, valid = true}
    else let
        val cp = scalar_value_read(text, bidi_source_index(work, bidi_sequence_index(seq, i)))
    in
        if cp >= 0 then
            step{s}(stack, pairs, bidi_bracket_info(data, cp), cp, i, depth)
        else
            @{depth = depth, valid = false}
    end

(* false at the first position whose bracket breaks BD16 (a full stack or an unreadable scalar). *)
fun scan{s:nat | s <= SZ_MAX}{w:nat}{m,i:nat | i + m <= s}{d:nat | d <= BRACKET_STACK} .<m>. (
    m: int(m),
    data: !BidiBrackets,
    text: !ScalarText,
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    stack: !arrayptr(StackSlot(s), BRACKET_STACK),
    pairs: !arrayptr(PosOf(s), s),
    i: int(i),
    depth: int(d)
):<1> bool =
    if m = 0 then
        true
    else let
        val state = pair_one(data, text, work, seq, stack, pairs, i, depth)
    in
        if not(state.valid) then
            false
        else
            scan(m - 1, data, text, work, seq, stack, pairs, i + 1, state.depth)
    end

(* The stack's slots hold positions of the sequence: their initial witness is position 0, so a
   sequence of no scalars (nothing to pair) needs no stack. *)
fn paired{w:nat}{s:pos | s <= SZ_MAX}(
    data: !BidiBrackets,
    text: !ScalarText,
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    pairs: !arrayptr(PosOf(s), s),
    n: int(s)
):<1> bool = let
    val empty: StackSlot(s) = @{closer = 0, at = 0}
    val stack = mem_array_make_elt<StackSlot(s)>(i2sz(63), empty)
    val valid = scan(n, data, text, work, seq, stack, pairs, 0, 0)
    val () = mem_array_free(stack, i2sz(63))
in
    valid
end

(* A sequence that breaks BD16 has no pairs: the column is cleared again. *)
implement bidi_bracket_pairs{w,s}(data, text, work, seq) = let
    val n = bidi_sequence_count(seq)
    val none: PosOf(s) = ~1
    val pairs = mem_array_make_elt<PosOf(s)>(i2sz(n), none)
in
    if n = 0 then
        pairs
    else if paired(data, text, work, seq, pairs, n) then
        pairs
    else let
        val () = clear_pairs(n, pairs, 0)
    in
        pairs
    end
end
