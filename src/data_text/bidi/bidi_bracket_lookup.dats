#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
#include "data_text/private/text_nat.hats"
#include "foundation/sorted_search.hats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_bracket_data.sats"

implement bidi_bracket_kind_of(code) =
    case+ code of
    | 0 => NoBracket()
    | 1 => OpenBracket()
    | 2 => CloseBracket()
    | _ => NoBracket() (* table rows are range-checked at load *)

implement bidi_bracket_is_open(kind) =
    case+ kind of
    | NoBracket() => false
    | OpenBracket() => true
    | CloseBracket() => false

implement bidi_bracket_is_close(kind) =
    case+ kind of
    | NoBracket() => false
    | OpenBracket() => false
    | CloseBracket() => true

implement bidi_bracket_canonical(cp) =
    if cp = 9002 then
        12297
    else
        text_nat_of("bidi_bracket_canonical", cp)

fn row_word{c,n:nat | 12 * n <= c; c <= SZ_MAX}{r:nat | r < n}{f:nat | f < 3}(
    rows: !BufN(c),
    count: int(n),
    r: int(r),
    field: int(f)
):<> int = bufn_get32(rows, 3 * r + field)

(* Row of cp by binary search, ~1 when absent: the rows are sorted by their first word. *)
fn find{c,n:nat | 12 * n <= c; c <= SZ_MAX}(
    rows: !BufN(c),
    count: int(n),
    cp: int
):<1> [i:int | ~1 <= i; i < n] int(i) = let
    stadef fit = lam (k: int) => ROWS_HELD(12 * k, c)

    implement bsearch_rows$order<BufN(c),int(n)><fit> {m,i}(pf | rows, held, i, x) = let
        prval ROWS_HELD() = pf
    in
        sorted_order_key(x, bufn_get32(rows, 3 * i))
    end
in
    bsearch_rows<BufN(c),int(n)><fit> {n}(ROWS_HELD() | rows, count, cp, 0, count)
end

fn row_info{c,n:nat | 12 * n <= c; c <= SZ_MAX}{i:nat | i < n}(
    rows: !BufN(c),
    count: int(n),
    slot: int(i)
):<1> BracketInfo =
    @{
        kind = bidi_bracket_kind_of(row_word(rows, count, slot, 2)),
        paired = row_word(rows, count, slot, 1)
    }

(* The raw-rows faces read the capacity once for its size bound; the table faces have it in the type. *)
implement bidi_bracket_slot(rows, count, cp) = let
    val capacity = bufn_capacity(rows) (* its type states the capacity is a size *)
in
    find(rows, count, cp)
end

implement bidi_bracket_row(rows, count, slot) = let
    val capacity = bufn_capacity(rows) (* its type states the capacity is a size *)
in
    row_info(rows, count, slot)
end

implement bidi_bracket_info(data, cp) = let
    val+ BidiBrackets(rows, count) = data
    val slot = find(rows, count, cp)
in
    if slot < 0 then
        @{kind = NoBracket(), paired = cp}
    else
        row_info(rows, count, slot)
end

implement bidi_brackets_dispose(data) = let
    val+ ~BidiBrackets(rows, count) = data
in
    bufn_free(rows)
end
