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
staload "data_text/bidi/bidi_mirror.sats"

vtypedef Rows(l:addr,c:int) = arrayptr(MirrorRow, l, c)

(* The mirror of cp, cp itself when it has none: the rows are sorted by scalar. *)
fn search{l:addr}{c,n:nat | n <= c; c <= SZ_MAX}(
    rows: !Rows(l, c),
    count: int(n),
    cp: UnicodeScalar
):<1> UnicodeScalar = let
    stadef fit = lam (k: int) => ROWS_HELD(k, c)

    implement bsearch_rows$order<Rows(l,c),int(n)><fit> {m,i}(pf | rows, held, i, x) = let
        prval ROWS_HELD() = pf
        val row = arrayptr_get_at<MirrorRow>(rows, g1int2uint_int_size(i))
    in
        sorted_order_key(x, row.cp)
    end

    val at = bsearch_rows<Rows(l,c),int(n)><fit> {n}(ROWS_HELD() | rows, count, cp, 0, count)
in
    if at >= 0 then let
        val row = arrayptr_get_at<MirrorRow>(rows, g1int2uint_int_size(at))
    in
        row.mirror
    end else
        cp
end

implement bidi_mirror_codepoint(data, cp, level) =
    if level % 2 = 0 then
        cp
    else let
        val+ BidiMirrors(rows, room, count) = data
    in
        search(rows, count, cp)
    end

implement bidi_mirror_count(data) = let
    val+ BidiMirrors(rows, room, count) = data
in
    count
end

implement bidi_mirrors_dispose(data) = let
    val+ ~BidiMirrors(rows, room, count) = data
in
    mem_array_free<MirrorRow>(rows, g1int2uint_int_size(room))
end
