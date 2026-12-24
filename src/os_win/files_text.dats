#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "os_win/files_text.sats"

fun bytes_put{c,m,k:nat | k <= m; k < c; m <= SZ_MAX}{i:nat | i <= k} .<k-i>. (
    dst: !BufN(c),
    text: !BufN(m),
    k: int(k),
    i: int(i)
):<!wrt> void =
    if i < k then let
        val () = bufn_set(dst, i, bufn_get(text, i))
    in
        bytes_put(dst, text, k, i + 1)
    end else
        bufn_set(dst, i, 0)

fn put_whole{c,n,m:nat | n <= c; m <= SZ_MAX}(
    text: !BufN(m),
    dst: !BufN(c),
    n: int(n)
):<!wrt> bool = let
    val size = bufn_len(text)
in
    if size < n then let
        val () = bytes_put(dst, text, size, 0)
    in
        true
    end else
        false
end

implement text_into(text, dst, n) = let
    val () = buf_index_borrow(text)
    val put = put_whole(text, dst, n)
    val () = buf_unindex_borrow(text)
in
    put
end
