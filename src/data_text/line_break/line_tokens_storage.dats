#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_tokens.sats"

implement line_missing() =
    @{
        kind = LMissing(),
        cp = ~1,
        facts = @{east = false, initial = false, final = false, potential = false},
        zwj = false,
        source = ~1
    }

(* Each column is allocated with room for cap tokens (the spare byte of
   bufn_make covers cap = 0), so the capacities are facts, not checks. *)
implement line_tokens_make{cap}(capacity) = let
    val bytes = 4 * capacity + 4
in
    LineTokensOf(
        bufn_make(bytes),
        bufn_make(bytes),
        bufn_make(bytes),
        bufn_make(bytes),
        bufn_make(capacity + 1),
        0
    )
end

fun flag(b: bool): int = if b then 1 else 0

implement line_tokens_put{cap,i}(tokens, index, t) = let
    val+ LineTokensOf(kinds, points, facts, starts, joins, n) = tokens
    val () = bufn_set32(kinds, index, line_class_code(t.kind))
    val () = bufn_set32(points, index, t.cp)
    val () = bufn_set32(starts, index, t.source)
    val () = bufn_set(joins, index, flag(t.zwj))
    val () = bufn_set(facts, 4 * index, flag(t.facts.east))
    val () = bufn_set(facts, 4 * index + 1, flag(t.facts.initial))
    val () = bufn_set(facts, 4 * index + 2, flag(t.facts.final))
in
    bufn_set(facts, 4 * index + 3, flag(t.facts.potential))
end

implement line_tokens_mark{cap,i}(tokens, index, zwj) = let
    val+ LineTokensOf(kinds, points, facts, starts, joins, n) = tokens
in
    bufn_set(joins, index, flag(zwj))
end

fun token_at
    {a,b,c,d,e,i:nat | 4 * i + 4 <= a; 4 * i + 4 <= b; 4 * i + 4 <= c; 4 * i + 4 <= d; i < e}
(
    kinds: !BufN(a),
    points: !BufN(b),
    facts: !BufN(c),
    starts: !BufN(d),
    joins: !BufN(e),
    index: int(i)
): LineToken =
    @{
        kind = line_class_of(bufn_get32(kinds, index)),
        cp = bufn_get32(points, index),
        facts = @{
            east = ine(bufn_get(facts, 4 * index), 0),
            initial = ine(bufn_get(facts, 4 * index + 1), 0),
            final = ine(bufn_get(facts, 4 * index + 2), 0),
            potential = ine(bufn_get(facts, 4 * index + 3), 0)
        },
        zwj = ine(bufn_get(joins, index), 0),
        source = bufn_get32(starts, index)
    }

(* A position outside the written tokens is the LMissing context, by contract. *)
implement line_tokens_get(tokens, index) =
    case+ tokens of
    | @LineTokensOf(kinds, points, facts, starts, joins, n) => let
            val i = airlock_int(index)
            val r =
                if i >= 0 then (
                    if i < n then
                        token_at(kinds, points, facts, starts, joins, i)
                    else
                        line_missing()
                ) else
                    line_missing()
            prval () = fold@(tokens)
        in
            r
        end

implement line_tokens_count(tokens) = let
    val+ LineTokensOf(a, b, c, d, e, n) = tokens
in
    n
end

implement line_tokens_finish(tokens, count) = let
    val+ ~LineTokensOf(a, b, c, d, e, n) = tokens
in
    LineTokensOf(a, b, c, d, e, count)
end

implement line_tokens_dispose(tokens) = let
    val+ ~LineTokensOf(a, b, c, d, e, n) = tokens
in
    bufn_free(a);
    bufn_free(b);
    bufn_free(c);
    bufn_free(d);
    bufn_free(e)
end
