#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
#include "foundation/checked_ix.hats"

implement scalar_text_of(values, starts, ends, count, errors) = let
    val size = bufn_capacity(values)
in
    ScalarText(values, starts, ends, count, errors)
end

implement scalar_count(text) = let
    val+ ScalarText(values, starts, ends, count, errors) = text
in
    count
end

implement scalar_errors(text) = let
    val+ ScalarText(values, starts, ends, count, errors) = text
in
    errors
end

(* The one reader of a stored column word (the columns are word buffers, so the range of a word
   is not in its type): a negative word is logged under the reader's name and read as 0. *)
fn stored_nat{c,i:nat | 4 * i + 4 <= c}(
    site: string,
    column: !BufN(c),
    index: int(i)
):<1> [v:nat] int(v) = let
    val word = bufn_get32(column, index)
in
    if word >= 0 then
        word
    else let
        val () = int_range_rejected(site, word)
    in
        0
    end
end

implement scalar_value_at(text, index) = let
    val+ ScalarText(values, starts, ends, count, errors) = text
in
    stored_nat("scalar_value_at", values, index)
end

implement scalar_start_at(text, index) = let
    val+ ScalarText(values, starts, ends, count, errors) = text
in
    stored_nat("scalar_start_at", starts, index)
end

implement scalar_end_at(text, index) = let
    val+ ScalarText(values, starts, ends, count, errors) = text
in
    stored_nat("scalar_end_at", ends, index)
end

implement scalar_put_at(text, index, value, start, finish) = let
    val+ ScalarText(values, starts, ends, count, errors) = text
    val () = bufn_set32(values, index, value)
    val () = bufn_set32(starts, index, start)
in
    bufn_set32(ends, index, finish)
end

(* The module's one index gate: an index from outside the text is lifted once, and the
   comparisons with 0 and the static count are the whole check (airlock_int states nothing).
   The result is the index or ~1. *)
fn scalar_index{n:nat}(text: !ScalarTextOf(n), index: int):<> [k:int | ~1 <= k; k < n] int(k) = let
    val+ ScalarText(values, starts, ends, count, errors) = text
    val k = airlock_int(index)
in
    if k < 0 then ~1 else if k >= count then ~1 else k
end

implement scalar_value_read(text, index) = let
    val k = scalar_index(text, index)
in
    if k >= 0 then scalar_value_at(text, k) else ~1
end

implement scalar_start_read(text, index) = let
    val k = scalar_index(text, index)
in
    if k >= 0 then scalar_start_at(text, k) else ~1
end

implement scalar_end_read(text, index) = let
    val k = scalar_index(text, index)
in
    if k >= 0 then scalar_end_at(text, k) else ~1
end

implement scalar_value_is(text, index, want) = let
    val k = scalar_index(text, index)
in
    if k >= 0 then
        scalar_value_at(text, k) = want
    else
        false
end

implement scalar_start_is(text, index, want) = let
    val k = scalar_index(text, index)
in
    if k >= 0 then
        scalar_start_at(text, k) = want
    else
        false
end

implement scalar_end_is(text, index, want) = let
    val k = scalar_index(text, index)
in
    if k >= 0 then
        scalar_end_at(text, k) = want
    else
        false
end

implement scalar_dispose(text) = let
    val+ ~ScalarText(values, starts, ends, count, errors) = text
    val () = bufn_free(values)
    and () = bufn_free(starts)
in
    bufn_free(ends)
end
