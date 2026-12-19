#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/utf8/utf8_work.sats"

fn store_scalar{a,b,c,i:nat | 4 * (i + 1) <= a; 4 * (i + 1) <= b; 4 * (i + 1) <= c}(
    values: !BufN(a),
    starts: !BufN(b),
    ends: !BufN(c),
    index: int(i),
    cp: int,
    next: int,
    start: int
):<!wrt> void = let
    val () = bufn_set32(values, index, cp)
    val () = bufn_set32(starts, index, start)
in
    bufn_set32(ends, index, next)
end

fun store
    {l,o:nat | o <= l}
    {a,b,c,i,n:nat | i + n <= SZ_MAX; 4 * (i + n) <= a; 4 * (i + n) <= b; 4 * (i + n) <= c}
    .<n>.
(
    n: int(n),
    length: int(l),
    source: !Buf,
    offset: int(o),
    values: !BufN(a),
    starts: !BufN(b),
    ends: !BufN(c),
    index: int(i)
):<1> bool =
    (* false: the storing pass met a different byte count than the measuring pass. *)
    if n = 0 then
        offset = length
    else if offset >= length then
        false
    else let
        val item = utf8_unit_of{o}{l}(utf8_advance(source, length, offset))
        val () = store_scalar(values, starts, ends, index, item.cp, item.next, offset)
    in
        store(n - 1, length, source, item.next, values, starts, ends, index + 1)
    end

implement utf8_store(source, length, values, starts, ends, count) =
    store(count, length, source, 0, values, starts, ends, 0)
