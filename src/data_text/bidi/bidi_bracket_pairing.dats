#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/bidi/bidi_sequence.sats"
staload "data_text/bidi/bidi_predicates.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "data_text/bidi/bidi_bracket_pairs.sats"
#include "data_text/private/buf_slot.hats"

(* The open-bracket stack holds at most 63 entries of two words: 504 bytes. *)
stadef BRACKET_STACK_BYTES = 504

typedef PairState(d:int) = @{
    depth = int(d),
    valid = bool
}

typedef Depth = [d:nat | d <= 63] int(d)
typedef PairStep = [d:nat | d <= 63] PairState(d)

fun init_pairs{c,m,i:nat | 4 * (i + m) <= c} .<m>. (m: int(m), pairs: !BufN(c), i: int(i)): void =
    if m = 0 then
        ()
    else let
        val () = bufn_set32(pairs, i, ~1)
    in
        init_pairs(m - 1, pairs, i + 1)
    end

(* Entries m-1 down to 0 remain; the entry count m is the metric. *)
fun find_close{m:nat | m <= 63} .<m>. (
    m: int(m),
    stack: !BufN(BRACKET_STACK_BYTES),
    cp: int
): [at:int | ~1 <= at; at < m] int(at) =
    if m = 0 then
        ~1
    else if ieq(bufn_get32(stack, 2 * (m - 1)), cp) then
        m - 1
    else
        find_close(m - 1, stack, cp)

fun push_open{d:nat | d <= 63}(
    stack: !BufN(BRACKET_STACK_BYTES),
    info: BracketInfo,
    i: int,
    depth: int(d)
): PairStep =
    if depth = 63 then
        @{depth = depth, valid = false}
    else let
        val () = bufn_set32(stack, 2 * depth, bidi_bracket_canonical(info.paired))
        val () = bufn_set32(stack, 2 * depth + 1, i)
    in
        @{depth = depth + 1, valid = true}
    end

fun close_pair{d:nat | d <= 63}{s,c:nat | 4 * s <= c}(
    stack: !BufN(BRACKET_STACK_BYTES),
    pairs: !BufN(c),
    count: int(s),
    cp: int,
    i: int,
    depth: int(d)
): PairStep = let
    val at = find_close(depth, stack, bidi_bracket_canonical(cp))
in
    if at < 0 then
        @{depth = depth, valid = true}
    else let
        val opening = airlock_int(bufn_get32(stack, 2 * at + 1))
    in
        if opening < 0 then
            @{depth = depth, valid = false}
        else if opening >= count then
            @{depth = depth, valid = false}
        else let
            val () = bufn_set32(pairs, opening, i)
        in
            @{depth = at, valid = true}
        end
    end
end

fun step{d:nat | d <= 63}{s,c:nat | 4 * s <= c}(
    stack: !BufN(BRACKET_STACK_BYTES),
    pairs: !BufN(c),
    count: int(s),
    info: BracketInfo,
    cp: int,
    i: int,
    depth: int(d)
): PairStep =
    case+ info.kind of
    | NoBracket() => @{depth = depth, valid = true}
    | OpenBracket() => push_open(stack, info, i, depth)
    | CloseBracket() => close_pair(stack, pairs, count, cp, i, depth)

fun pair_one{s:nat}{w:nat}{c:nat | 4 * s <= c}{i:nat | i < s}{d:nat | d <= 63}(
    data: !BidiBrackets,
    text: !ScalarText,
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    stack: !BufN(BRACKET_STACK_BYTES),
    pairs: !BufN(c),
    i: int(i),
    depth: int(d)
): PairStep =
    if not(bidi_is_other(bidi_sequence_class(work, seq, i))) then
        @{depth = depth, valid = true}
    else let
        val @(found, cp) =
            scalar_value_opt(text, bidi_source_index(work, bidi_sequence_index(seq, i)))
    in
        if found then
            step(stack, pairs, bidi_sequence_count(seq), bidi_bracket_info(data, cp), cp, i, depth)
        else
            @{depth = depth, valid = false}
    end

fun scan{s:nat}{w:nat}{c:nat | 4 * s <= c}{m,i:nat | i + m <= s}{d:nat | d <= 63} .<m>. (
    m: int(m),
    data: !BidiBrackets,
    text: !ScalarText,
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    stack: !BufN(BRACKET_STACK_BYTES),
    pairs: !BufN(c),
    i: int(i),
    depth: int(d)
): int =
    if m = 0 then
        1
    else let
        val state = pair_one(data, text, work, seq, stack, pairs, i, depth)
    in
        if not(state.valid) then
            0
        else
            scan(m - 1, data, text, work, seq, stack, pairs, i + 1, state.depth)
    end

implement bidi_bracket_pairs(data, text, work, seq) = let
    val n = bidi_sequence_count(seq)
    val pairs = alloc(4 * n)
    val stack = bufn_make(504)
    val () = init_pairs(n, pairs, 0)
    val valid = scan(n, data, text, work, seq, stack, pairs, 0, 0)
    val () = bufn_free(stack)
    val () =
        if ieq(valid, 0) then
            init_pairs(n, pairs, 0)
        else
            ()
in
    pairs
end
