#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "win/private/table_rows.hats"
#include "win/private/symbol_rows.hats"

staload "win/key_symbol.sats"
staload "win/private/symbol_tables.sats"
staload "data_text/unicode/unicode_scalar.sats"

implement symbol_listed_char(symbol) = let
    val r = row_of{CHAR_ROWS}(char_keys(), CHAR_ROW_COUNT, symbol)
in
    if r < 0 then 0 else digits3(char_values(), 3 * r)
end

(* Where a symbol lies in a run of letters: how far from its first, ~1 when it is none of them. The last is
   span from the first, and one letter is step from the next. *)
fn run_place{x,first,span:nat}{step:pos}(
    x: int(x),
    first: int(first),
    span: int(span),
    step: int(step)
):<> [d:int | d == ~1 || (0 <= d && d == x - first)] int(d) =
    if x < first then
        ~1
    else if x - first > span then
        ~1
    else if (x - first) % step = 0 then
        x - first
    else
        ~1

(* The place of a symbol in the run of row r of the lower-case letters. *)
fn lower_place{r:nat | r < LOWER_RUNS}(
    symbol: KeySymbol,
    r: int(r)
):<> [d:int | ~1 <= d; d < 4096] int(d) = let
    val span = digits2(lower_values(), 8 * r)
    val step = 1 + digit(lower_values(), 8 * r + 2) / 2
    val d = run_place(symbol, digits5(lower_keys(), 5 * r), span, step)
in
    if d <= span then d else ~1
end

implement symbol_is_lower(symbol) = let
    val r = row_at_most{LOWER_RUNS}(lower_keys(), symbol, 0, LOWER_RUN_COUNT)
in
    if r < 0 then
        false
    else
        lower_place(symbol, r) >= 0
end

implement symbol_upper(symbol) = let
    val r = row_at_most{LOWER_RUNS}(lower_keys(), symbol, 0, LOWER_RUN_COUNT)
in
    if r < 0 then
        symbol
    else let
        val d = lower_place(symbol, r)
    in
        if d < 0 then
            symbol
        else
            digits5(lower_values(), 8 * r + 3) + d
    end
end

implement symbol_is_upper(symbol) = let
    val r = row_at_most{UPPER_RUNS}(upper_keys(), symbol, 0, UPPER_RUN_COUNT)
in
    if r < 0 then
        false
    else let
        val span = digits2(upper_values(), 3 * r)
        val step = 1 + digit(upper_values(), 3 * r + 2) / 2
    in
        run_place(symbol, digits5(upper_keys(), 5 * r), span, step) >= 0
    end
end
