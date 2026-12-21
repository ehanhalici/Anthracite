#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
#include "mem_array.hats"
staload "data_text/unicode/unicode_scalar.sats"
#include "foundation/sorted_search.hats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_bracket_data.sats"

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

implement bidi_bracket_canonical(cp) = if cp = 9002 then 12297 else cp

fn kind_of(code: BracketCode):<> BracketKind = if code = 1 then OpenBracket() else CloseBracket()

vtypedef Rows(l:addr,c:int) = arrayptr(BracketRow, l, c)

(* Row of cp by binary search, ~1 when absent: the rows are sorted by their scalar. *)
fn find{l:addr}{c,n:nat | n <= c; n <= SZ_MAX}(
    rows: !Rows(l, c),
    count: int(n),
    cp: UnicodeScalar
):<1> [i:int | ~1 <= i; i < n] int(i) = let
    stadef fit = lam (k: int) => ROWS_HELD(k, c)

    implement bsearch_rows$order<Rows(l,c),int(n)><fit> {m,i}(pf | rows, held, i, x) = let
        prval ROWS_HELD() = pf
        val row = arrayptr_get_at<BracketRow>(rows, g1int2uint_int_size(i))
    in
        sorted_order_key(x, row.cp)
    end
in
    bsearch_rows<Rows(l,c),int(n)><fit> {n}(ROWS_HELD() | rows, count, cp, 0, count)
end

implement bidi_bracket_count(data) = let
    val+ BidiBrackets(rows, room, count) = data
in
    count
end

implement bidi_bracket_slot(data, cp) = let
    val+ BidiBrackets(rows, room, count) = data
in
    find(rows, count, cp)
end

implement bidi_bracket_at(data, slot) = let
    val+ BidiBrackets(rows, room, count) = data
in
    arrayptr_get_at<BracketRow>(rows, g1int2uint_int_size(slot))
end

implement bidi_bracket_row(data, slot) = let
    val row = bidi_bracket_at(data, slot)
in
    @{kind = kind_of(row.kind), paired = row.paired}
end

implement bidi_bracket_info(data, cp) = let
    val slot = bidi_bracket_slot(data, cp)
in
    if slot < 0 then
        @{kind = NoBracket(), paired = cp}
    else
        bidi_bracket_row(data, slot)
end

implement bidi_brackets_dispose(data) = let
    val+ ~BidiBrackets(rows, room, count) = data
in
    mem_array_free<BracketRow>(rows, g1int2uint_int_size(room))
end
