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
staload "data_text/bidi/bidi_mirror.sats"

(* The mirror of cp, cp itself when it has none: the rows (cp, mirror) are sorted by cp. *)
fn search{c,n:nat | 8 * n <= c; c <= SZ_MAX}(rows: !BufN(c), count: int(n), cp: int):<1> int = let
    stadef fit = lam (k: int) => ROWS_HELD(8 * k, c)

    implement bsearch_rows$order<BufN(c),int(n)><fit> {m,i}(pf | rows, held, i, x) = let
        prval ROWS_HELD() = pf
    in
        sorted_order_key(x, bufn_get32(rows, 2 * i))
    end

    val row = bsearch_rows<BufN(c),int(n)><fit> {n}(ROWS_HELD() | rows, count, cp, 0, count)
in
    if row >= 0 then
        bufn_get32(rows, 2 * row + 1)
    else
        cp
end

(* cp is a plain int on the face (its callers read it untyped), so the result is read once. *)
fn mirrored(data: !BidiMirrors, cp: int, level: BidiLevel):<1> int =
    if level % 2 = 0 then
        cp
    else let
        val+ BidiMirrors(rows, count) = data
    in
        search(rows, count, cp)
    end

implement bidi_mirror_codepoint(data, cp, level) =
    text_nat_of("bidi_mirror_codepoint", mirrored(data, cp, level))

implement bidi_mirrors_dispose(data) = let
    val+ ~BidiMirrors(rows, count) = data
in
    bufn_free(rows)
end
