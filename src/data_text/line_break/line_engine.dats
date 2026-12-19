#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_engine.sats"
staload "data_text/line_break/line_source.sats"
staload "data_text/line_break/line_tokens.sats"
staload "data_text/line_break/line_break_map.sats"
staload "data_text/line_break/line_context.sats"
staload "data_text/line_break/line_rules.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/unicode/unicode_db.sats"

(* Token index decides the boundary before its own source scalar: a slot of the text's map, by the
   element type of the token sources (no slot is ever outside the map). *)
fun boundaries{k,n,index:nat | 4 * k <= SZ_MAX; n <= k; index <= n} .<n-index>. (
    tokens: !LineTokensOf(k),
    result: !LineBreakMapOf(k),
    index: int(index),
    n: int(n),
    state: LineState
):<1> void =
    if index >= n then
        ()
    else let
        val context = line_context_make(tokens, index, state)
        val () = line_breaks_put_at(
            result,
            line_tokens_source(tokens, index),
            line_finalize(line_decide(context))
        )
        val next = line_state_advance(state, context.right, index)
    in
        boundaries(tokens, result, index + 1, n, next)
    end

fn run{k:nat | 4 * k <= SZ_MAX}(tokens: !LineTokensOf(k), result: !LineBreakMapOf(k)):<1> void = let
    val n = line_tokens_count(tokens)
    val first = line_tokens_get(tokens, 0)
    val state = line_state_advance(line_state_initial(), first, 0)
in
    if n > 0 then
        boundaries(tokens, result, 1, n, state)
    else
        ()
end

(* The tokens of k scalars: the scalar columns are sizes, so 4 * k <= SZ_MAX. *)
implement line_boundaries{k}(map, width, category, emoji, text) = let
    val tokens = line_tokens_build(map, width, category, emoji, text)
    val n = scalar_count(text)
    val result = line_breaks_sized(n)
    val () = run(tokens, result)
    val () = line_breaks_put_at(result, n, BreakMandatory())
    val () = line_tokens_dispose(tokens)
in
    LineBoundariesMade(result)
end
