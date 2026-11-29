#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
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

fun boundaries{k,n,index:nat | index <= n} .<n-index>. (
    tokens: !LineTokens,
    result: !LineBreakMapOf(k),
    index: int(index),
    n: int(n),
    state: LineState
): bool =
    if index >= n then
        true
    else let
        val context = line_context_make(tokens, index, state)
    in
        if line_breaks_put_opt(result, context.right.source, line_finalize(line_decide(context)))
        then let
            val next = line_state_advance(state, context.right, index)
        in
            boundaries(tokens, result, index + 1, n, next)
        end else
            false
    end

fun run{k:nat}(tokens: !LineTokens, result: !LineBreakMapOf(k)): bool = let
    val n = line_tokens_count(tokens)
    val first = line_tokens_get(tokens, 0)
    val state = line_state_advance(line_state_initial(), first, 0)
in
    if n > 0 then
        boundaries(tokens, result, 1, n, state)
    else
        true
end

implement line_boundaries(map, width, category, emoji, text) = let
    val tokens = line_tokens_build(map, width, category, emoji, text)
    val n = scalar_count(text)
    val result = line_breaks_make(n)
    val ok = run(tokens, result)
    val () = line_breaks_put_at(result, n, BreakMandatory())
    val () = line_tokens_dispose(tokens)
in
    if ok then
        LineBoundariesMade(result)
    else let
        val () = line_breaks_dispose(result)
    in
        LineBoundariesRejected()
    end
end
