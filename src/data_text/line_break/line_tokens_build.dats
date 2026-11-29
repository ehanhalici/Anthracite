#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_source.sats"
staload "data_text/line_break/line_tokens.sats"
staload "data_text/line_break/line_groups.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/unicode/unicode_db.sats"

fun normalized_token(t: LineToken): LineToken =
    if line_is_combining(t.kind) then
        line_unbound_mark(t)
    else
        t

(* count tokens are written, count <= i < cap: the slot at count is free. *)
fun append{cap,k:nat | k < cap}(
    tokens: !LineTokensOf(cap),
    t: LineToken,
    count: int(k)
): @(int(k + 1), LineClass) = let
    val token = normalized_token(t)
    val () = line_tokens_put(tokens, count, token)
in
    @(count + 1, token.kind)
end

fun consume{cap,k:nat | k < cap}(
    tokens: !LineTokensOf(cap),
    t: LineToken,
    count: int(k),
    previous: LineClass
): [m:nat | m <= k + 1] @(int(m), LineClass) =
    if line_is_combining(t.kind) andalso line_accepts_marks(previous) then (
        if count >= 1 then let
            val () = line_tokens_mark(tokens, count - 1, t.zwj)
        in
            @(count, previous)
        end else
            append(tokens, t, count)
    ) else
        append(tokens, t, count)

fun build{cap,i,k:nat | i <= cap; k <= i} .<cap-i>. (
    map: !PropertyMap(4),
    width: !PropertyMap(5),
    category: !PropertyMap(6),
    emoji: !UnicodeDb,
    text: !ScalarTextOf(cap),
    tokens: !LineTokensOf(cap),
    i: int(i),
    n: int(cap),
    count: int(k),
    previous: LineClass
): [m:nat | m <= cap] int(m) =
    if i >= n then
        count
    else let
        val token = line_source_token(map, width, category, emoji, scalar_value_at(text, i), i)
        val @(next, kind) = consume(tokens, token, count, previous)
    in
        build(map, width, category, emoji, text, tokens, i + 1, n, next, kind)
    end

implement line_tokens_build(map, width, category, emoji, text) = let
    val n = scalar_count(text)
    val tokens = line_tokens_make(n)
    val count = build(map, width, category, emoji, text, tokens, 0, n, 0, LMissing())
in
    line_tokens_finish(tokens, count)
end
