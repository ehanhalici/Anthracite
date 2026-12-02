#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/arith.sats"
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

(* count tokens are written, count <= i < cap: the slot at count is free; scalar i is its source. *)
fun append{cap,k,i:nat | 4 * cap <= SZ_MAX; k < cap; i < cap}(
    tokens: !LineTokensOf(cap),
    t: LineToken,
    count: int(k),
    i: int(i)
): @(int(k + 1), LineClass) = let
    val token = normalized_token(t)
    val () = line_tokens_put(tokens, count, token, i)
in
    @(count + 1, token.kind)
end

fun consume{cap,k,i:nat | 4 * cap <= SZ_MAX; k <= i; i < cap}(
    tokens: !LineTokensOf(cap),
    t: LineToken,
    count: int(k),
    i: int(i),
    previous: LineClass
): [m:nat | m <= k + 1] @(int(m), LineClass) =
    if line_is_combining(t.kind) andalso line_accepts_marks(previous) then (
        if count >= 1 then let
            val () = line_tokens_mark(tokens, count - 1, t.zwj)
        in
            @(count, previous)
        end else
            append(tokens, t, count, i)
    ) else
        append(tokens, t, count, i)

fun build{cap,i,k:nat | 4 * cap <= SZ_MAX; i <= cap; k <= i} .<cap-i>. (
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
        val token = line_source_token(map, width, category, emoji, scalar_value_at(text, i))
        val @(next, kind) = consume(tokens, token, count, i, previous)
    in
        build(map, width, category, emoji, text, tokens, i + 1, n, next, kind)
    end

(* The value column of a text of k scalars holds 4 * k bytes and is a size: the bound of every
   token column below. *)
fn scalar_columns{k:nat}(text: !ScalarTextOf(k)): [4 * k <= SZ_MAX] void = let
    val+ ScalarText(values, starts, ends, count, errors) = text
    val bytes = bufn_capacity(values)
in
    ()
end

implement line_tokens_build{k}(map, width, category, emoji, text) = let
    val () = scalar_columns(text)
    val n = scalar_count(text)
    val tokens = line_tokens_make(n)
    val count = build(map, width, category, emoji, text, tokens, 0, n, 0, LMissing())
in
    line_tokens_finish(tokens, count)
end
