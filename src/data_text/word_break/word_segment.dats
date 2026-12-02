#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/word_break/word_types.sats"
staload "data_text/word_break/word_predicates.sats"

(* A scalar count is at most SZ_MAX: the three columns hold 4 * n bytes each and a buffer is a
   size, so the counter of a walk over the text cannot overflow. *)
fun text_count{n:nat}(text: !ScalarTextOf(n)): [n <= SZ_MAX] int(n) = let
    val+ ScalarText(values, starts, ends, count, errors) = text
    val capacity = bufn_capacity(values)
in
    count
end

fun next_index{n,i:nat | i <= n; n <= SZ_MAX} .<n-i>. (
    map: !PropertyMap(1),
    text: !ScalarTextOf(n),
    i: int(i),
    n: int(n)
): [j:int | i <= j; j <= n] int(j) =
    if i >= n then
        n
    else let
        val k = word_kind_of(property_value(map, scalar_value_at(text, i)))
    in
        if word_is_ignored(k) then
            next_index(map, text, i + 1, n)
        else
            i
    end

fun future{n,i:nat | i <= n; n <= SZ_MAX}(
    map: !PropertyMap(1),
    text: !ScalarTextOf(n),
    i: int(i),
    n: int(n)
): WordKind = let
    val index = next_index(map, text, i, n)
in
    if index >= n then
        WMissing()
    else
        word_kind_of(property_value(map, scalar_value_at(text, index)))
end

(* The output holds n+1 flags (capacity c > n): every write is proven. *)
fun segment{n,i,c:nat | i <= n; n < c; n <= SZ_MAX} .<n-i>. (
    map: !PropertyMap(1),
    db: !UnicodeDb,
    text: !ScalarTextOf(n),
    i: int(i),
    n: int(n),
    state: WordState,
    output: !BufN(c)
): void =
    if i >= n then
        bufn_set(output, n, 1)
    else let
        val cp = scalar_value_at(text, i)
        val k = word_kind_of(property_value(map, cp))
        val next =
            if word_needs_future(k) then
                future(map, text, i + 1, n)
            else
                WMissing()
        val step = word_step(map, db, state, cp, next)
        val () = bufn_set(output, i, if step.boundary then 1 else 0)
    in
        segment(map, db, text, i + 1, n, step.state, output)
    end

implement word_boundaries(map, db, text) = let
    val n = text_count(text)
    val output = bufn_make(n + 1)
    val () = segment(map, db, text, 0, n, word_initial(), output)
in
    buf_index_close(output)
end
