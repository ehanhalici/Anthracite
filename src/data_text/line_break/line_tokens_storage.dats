#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_tokens.sats"

implement line_missing() =
    @{
        kind = LMissing(),
        cp = ~1,
        facts = @{east = false, initial = false, final = false, potential = false},
        zwj = false
    }

(* Each column is allocated with room for cap tokens (the spare byte of
   bufn_make covers cap = 0), so the capacities are facts, not checks. *)
implement line_tokens_make{cap}(capacity) = let
    val size = g1int2uint_int_size(capacity)
in
    LineTokensOf(
        mem_array_make_elt<LineClassCode>(size, 0),
        mem_array_make_elt<UnicodeScalarRead>(size, 0),
        bufn_make(4 * capacity + 4),
        mem_array_make_elt<natLte(cap)>(size, 0),
        bufn_make(capacity + 1),
        capacity,
        0
    )
end

implement line_tokens_put{cap,i,s}(tokens, index, t, source) = let
    val+ LineTokensOf(kinds, points, facts, sources, joins, cap, n) = tokens
    val at = g1int2uint_int_size(index)
    val () = arrayptr_set_at<LineClassCode>(kinds, at, line_class_code(t.kind))
    val () = arrayptr_set_at<UnicodeScalarRead>(points, at, t.cp)
    val () = arrayptr_set_at<natLte(cap)>(sources, at, source)
    val () = bufn_set(joins, index, bool2int0(t.zwj))
    val () = bufn_set(facts, 4 * index, bool2int0(t.facts.east))
    val () = bufn_set(facts, 4 * index + 1, bool2int0(t.facts.initial))
    val () = bufn_set(facts, 4 * index + 2, bool2int0(t.facts.final))
in
    bufn_set(facts, 4 * index + 3, bool2int0(t.facts.potential))
end

implement line_tokens_mark{cap,i}(tokens, index, zwj) = let
    val+ LineTokensOf(kinds, points, facts, sources, joins, cap, n) = tokens
in
    bufn_set(joins, index, bool2int0(zwj))
end

fn token_at{cap,c,e,i:nat | 4 * cap <= SZ_MAX; i < cap; 4 * cap <= c; cap <= e}{lk,lp:addr}(
    kinds: !arrayptr(LineClassCode, lk, cap),
    points: !arrayptr(UnicodeScalarRead, lp, cap),
    facts: !BufN(c),
    joins: !BufN(e),
    index: int(i)
):<> LineToken = let
    val at = g1int2uint_int_size(index)
in
    @{
        kind = line_class_of(arrayptr_get_at<LineClassCode>(kinds, at)),
        cp = arrayptr_get_at<UnicodeScalarRead>(points, at),
        facts = @{
            east = bufn_get(facts, 4 * index) != 0,
            initial = bufn_get(facts, 4 * index + 1) != 0,
            final = bufn_get(facts, 4 * index + 2) != 0,
            potential = bufn_get(facts, 4 * index + 3) != 0
        },
        zwj = bufn_get(joins, index) != 0
    }
end

(* A position outside the written tokens is the LMissing context, by contract. *)
implement line_tokens_get(tokens, index) =
    case+ tokens of
    | @LineTokensOf(kinds, points, facts, sources, joins, cap, n) => let
            val r =
                if index < 0 then
                    line_missing()
                else if index >= n then
                    line_missing()
                else
                    token_at(kinds, points, facts, joins, index)
            prval () = fold@(tokens)
        in
            r
        end

implement line_tokens_source{cap,i}(tokens, index) = let
    val+ LineTokensOf(kinds, points, facts, sources, joins, cap, n) = tokens
in
    arrayptr_get_at<natLte(cap)>(sources, g1int2uint_int_size(index))
end

implement line_tokens_count(tokens) = let
    val+ LineTokensOf(a, b, c, d, e, cap, n) = tokens
in
    n
end

implement line_tokens_finish(tokens, count) = let
    val+ ~LineTokensOf(a, b, c, d, e, cap, n) = tokens
in
    LineTokensOf(a, b, c, d, e, cap, count)
end

fn sources_free{cap:nat}{l:addr}(sources: arrayptr(natLte(cap), l, cap), cap: int(cap)):<1> void =
    mem_array_free<natLte(cap)>(sources, g1int2uint_int_size(cap))

implement line_tokens_dispose(tokens) = let
    val+ ~LineTokensOf(a, b, c, d, e, cap, n) = tokens
in
    mem_array_free<LineClassCode>(a, g1int2uint_int_size(cap));
    mem_array_free<UnicodeScalarRead>(b, g1int2uint_int_size(cap));
    bufn_free(c);
    sources_free(d, cap);
    bufn_free(e)
end
