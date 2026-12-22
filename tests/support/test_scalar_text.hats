#ifndef ANTHRACITE_TEST_SCALAR_TEXT_HATS
#define ANTHRACITE_TEST_SCALAR_TEXT_HATS

#include "./../support/test_compare.hats"
(* Fixture texts and probes over the typed ScalarText. A fixture fills word columns (scalars, source
   starts, source ends) and scalar_text_of moves them into a text: a word that is no scalar or no
   source offset is a broken fixture and stops the test. The probes take any index and answer false
   (or ~1) outside the text. The including file staloads mem.sats, airlock.sats and
   data_text/utf8/utf8.sats. *)
#include "./test_nat.hats"
staload "data_text/unicode/unicode_scalar.sats"

(* A plain test number as a scalar or a source offset: anything else is a broken fixture. *)
fun test_scalar(word: int): UnicodeScalar = test_below(word, 1114112)

fun test_source_offset(word: int): SourceOffset = test_below(word, UTF8_DECODE_MAX_BYTES + 1)

fun test_scalar_text_fill
    {a,b,c,n,i:nat | i <= n; 4 * n <= a; 4 * n <= b; 4 * n <= c; n <= SCALAR_TEXT_LIMIT}
    .<n-i>.
(
    text: !ScalarTextOf(n),
    values: !BufN(a),
    starts: !BufN(b),
    ends: !BufN(c),
    n: int(n),
    i: int(i)
): void =
    if i >= n then
        ()
    else let
        val () = scalar_put_at(
            text,
            i,
            test_scalar(bufn_get32(values, i)),
            test_source_offset(bufn_get32(starts, i)),
            test_source_offset(bufn_get32(ends, i))
        )
    in
        test_scalar_text_fill(text, values, starts, ends, n, i + 1)
    end

fun scalar_text_of{a,b,c,n,e:nat | 4 * n <= a; 4 * n <= b; 4 * n <= c}(
    values: BufN(a),
    starts: BufN(b),
    ends: BufN(c),
    count: int(n),
    errors: int(e)
): ScalarTextOf(n) = let
    val room = bufn_capacity(values) (* its type states the capacity is a size *)
    val text = scalar_text_make(count, errors)
    val () = test_scalar_text_fill(text, values, starts, ends, count, 0)
    val () = bufn_free(values)
    val () = bufn_free(starts)
    val () = bufn_free(ends)
in
    text
end

(* index as an index of the text, ~1 outside. *)
fun test_scalar_index{n:nat}(
    text: !ScalarTextOf(n),
    index: int
): [k:int | ~1 <= k; k < n] int(k) = let
    val k = int_of_llint(llint_of_any_int(index))
in
    if k < 0 then
        ~1
    else if k >= scalar_count(text) then
        ~1
    else
        k
end

fun scalar_start_read{n:nat}(text: !ScalarTextOf(n), index: int): [v:int | v >= ~1] int(v) = let
    val k = test_scalar_index(text, index)
in
    if k >= 0 then scalar_start_at(text, k) else ~1
end

fun scalar_end_read{n:nat}(text: !ScalarTextOf(n), index: int): [v:int | v >= ~1] int(v) = let
    val k = test_scalar_index(text, index)
in
    if k >= 0 then scalar_end_at(text, k) else ~1
end

fun scalar_value_is{n:nat}(text: !ScalarTextOf(n), index: int, want: int): bool = let
    val k = test_scalar_index(text, index)
in
    if k >= 0 then
        ieq(scalar_value_at(text, k), want)
    else
        false
end

fun scalar_start_is{n:nat}(text: !ScalarTextOf(n), index: int, want: int): bool = let
    val k = test_scalar_index(text, index)
in
    if k >= 0 then
        ieq(scalar_start_at(text, k), want)
    else
        false
end

fun scalar_end_is{n:nat}(text: !ScalarTextOf(n), index: int, want: int): bool = let
    val k = test_scalar_index(text, index)
in
    if k >= 0 then
        ieq(scalar_end_at(text, k), want)
    else
        false
end

#endif
