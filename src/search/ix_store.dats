#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "search/ix_store.sats"

implement ix_files_make() = IxFiles(bufn_make(IX_FILE_BYTES), 0)

implement ix_files_free(files) = let
    val+ ~IxFiles(b, n) = files
in
    bufn_free(b)
end

implement ix_files_clear(files) = let
    val+ ~IxFiles(b, n) = files
    val () = bufn_set_len(b, 0)
in
    files := IxFiles(b, 0)
end

implement ix_file_count(ixf) = let
    val+ IxFiles(b, n) = ixf
in
    n
end

implement ix_file_total(ixf) = ix_file_count(ixf)

implement ix_file_ix(ixf, fid) = let
    val n = ix_file_count(ixf)
    val [i:int] i = airlock_int(fid)
in
    if i < 0 then
        None_vt()
    else if i < n then
        Some_vt(i)
    else
        None_vt()
end

(* Field f of record i: word 8*i + f, proven below the capacity by 32*n <= c. *)
implement ix_file_get(ixf, fid, field) = let
    val+ IxFiles(b, n) = ixf
in
    bufn_get32(b, 8 * fid + field)
end

implement ix_file_set(ixf, fid, field, v) = let
    val+ IxFiles(b, n) = ixf
in
    bufn_set32(b, 8 * fid + field, v)
end

(* The table grows through bufn_reserve, whose result capacity is a static
   index, so the eight stores of the new record are proven. *)
fn file_put{c,n:nat | 32 * n + 32 <= c; c <= SZ_MAX}(
    b: !BufN(c),
    n: int(n),
    poff: int,
    plen: int,
    sz: int,
    mt: int,
    st: int,
    dver: int,
    sfirst: int,
    scnt: int
):<!wrt> void = let
    val () = bufn_set32(b, 8 * n, poff)
    val () = bufn_set32(b, 8 * n + 1, plen)
    val () = bufn_set32(b, 8 * n + 2, sz)
    val () = bufn_set32(b, 8 * n + 3, mt)
    val () = bufn_set32(b, 8 * n + 4, st)
    val () = bufn_set32(b, 8 * n + 5, dver)
    val () = bufn_set32(b, 8 * n + 6, sfirst)
in
    bufn_set32(b, 8 * n + 7, scnt)
end

implement ix_file_add(ixf, poff, plen, sz, mt, st, dver, sfirst, scnt) = let
    val+ ~IxFiles(b0, n) = ixf
    var b = b0
    val () = bufn_reserve(b, 32 * n + 32)
    val () = file_put(b, n, poff, plen, sz, mt, st, dver, sfirst, scnt)
    val () = bufn_set_len(b, 32 * n + 32)
    val () = ixf := IxFiles(b, n + 1)
in
    n
end
