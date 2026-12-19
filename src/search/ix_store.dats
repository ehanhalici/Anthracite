#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "foundation/arith.sats"
staload "search/ix_store.sats"
#include "mem_array.hats"

(* Room for one record's time: the slots double when the records fill them. *)
macdef IX_MTIME_FIRST_SLOTS = 1

implement ix_files_make() =
    IxFiles(
        bufn_make(IX_FILE_BYTES),
        0,
        mem_array_make_elt<llint>(i2sz(IX_MTIME_FIRST_SLOTS), g0int2int_int_llint(0)),
        IX_MTIME_FIRST_SLOTS
    )

implement ix_files_free(files) = let
    val+ ~IxFiles(b, n, times, m) = files
    val () = mem_array_free<llint>(times, i2sz(m))
in
    bufn_free(b)
end

implement ix_files_clear(files) = let
    val+ ~IxFiles(b, n, times, m) = files
    val () = bufn_set_len(b, 0)
in
    files := IxFiles(b, 0, times, m)
end

implement ix_file_count(ixf) = let
    val+ IxFiles(b, n, times, m) = ixf
in
    n
end

implement ix_file_total(ixf) = ix_file_count(ixf)

implement ix_file_ix(ixf, fid) = let
    val n = ix_file_count(ixf)
in
    if fid < 0 then
        None_vt()
    else if fid < n then
        Some_vt(fid)
    else
        None_vt()
end

(* Field f of record i: word 8*i + f, proven below the capacity by 32*n <= c. *)
implement ix_file_get(ixf, fid, field) = let
    val+ IxFiles(b, n, times, m) = ixf
in
    bufn_get32(b, 8 * fid + field)
end

implement ix_file_set(ixf, fid, field, v) = let
    val+ IxFiles(b, n, times, m) = ixf
in
    bufn_set32(b, 8 * fid + field, v)
end

(* The word a record holds for a file whose size is not known (the catalog lives in memory
   only, no stored form outside this process); ix_file_size reads it back as SizeUnknown. *)
macdef IX_SIZE_UNKNOWN_WORD = ~1

(* A size as the word a record holds. *)
fn size_word(sz: !FileSize):<> int =
    case+ sz of
    | SizeKnown(bytes) => bytes
    | SizeUnknown() => IX_SIZE_UNKNOWN_WORD

implement ix_file_size_free(sz) =
    case+ sz of
    | ~SizeKnown(_) => ()
    | ~SizeUnknown() => ()

implement ix_file_size(ixf, fid) = let
    val w = ix_file_get(ixf, fid, IX_F_SIZE)
in
    if w >= 0 then SizeKnown(w) else SizeUnknown()
end

implement ix_file_set_size(ixf, fid, sz) = ix_file_set(ixf, fid, IX_F_SIZE, size_word(sz))

implement ix_file_size_is(ixf, fid, sz) = (ix_file_get(ixf, fid, IX_F_SIZE) = size_word(sz))

(* Record i < n <= m: a slot of the time array. *)
implement ix_file_mtime(ixf, fid) = let
    val+ IxFiles(b, n, times, m) = ixf
in
    arrayptr_get_at_gint<llint>(times, fid)
end

implement ix_file_set_mtime(ixf, fid, mt) = let
    val+ IxFiles(b, n, times, m) = ixf
in
    arrayptr_set_at_gint<llint>(times, fid, mt)
end

(* A time array with a free slot for record n, and its slot count. *)
vtypedef MtimesRoom(n:int) = [l:addr][m:int | n < m] @(arrayptr(llint, l, m), int(m))

(* Time slots for record n: the array as it is while n < m, else grown to 2 * n + 1 slots
   (32 * n + 32 <= SZ_MAX keeps the count far inside an int). *)
fn mtimes_room{l:addr}{n,m:nat | n <= m; 32 * n + 32 <= SZ_MAX}(
    times: arrayptr(llint, l, m),
    n: int(n),
    m: int(m)
):<1> MtimesRoom(n) =
    if n < m then
        (@(times, m): MtimesRoom(n))
    else let
        val slots = 2 * n + 1
        val grown = mem_array_grow<llint>(times, i2sz(m), i2sz(slots), g0int2int_int_llint(0))
    in
        (@(grown, slots): MtimesRoom(n))
    end

(* The table grows through bufn_reserve, whose result capacity is a static
   index, so the eight stores of the new record are proven. *)
fn file_put{c,n:nat | 32 * n + 32 <= c; c <= SZ_MAX}(
    b: !BufN(c),
    n: int(n),
    poff: int,
    plen: int,
    sz: int,
    st: int,
    dver: int,
    sfirst: int,
    scnt: int
):<!wrt> void = let
    val () = bufn_set32(b, 8 * n, poff)
    val () = bufn_set32(b, 8 * n + 1, plen)
    val () = bufn_set32(b, 8 * n + 2, sz)
    val () = bufn_set32(b, 8 * n + 3, 0)
    val () = bufn_set32(b, 8 * n + 4, st)
    val () = bufn_set32(b, 8 * n + 5, dver)
    val () = bufn_set32(b, 8 * n + 6, sfirst)
in
    bufn_set32(b, 8 * n + 7, scnt)
end

implement ix_file_add(ixf, poff, plen, sz, mt, st, dver, sfirst, scnt) = let
    val+ ~IxFiles(b0, n, times0, m0) = ixf
    var b = b0
    val () = bufn_reserve(b, 32 * n + 32)
    val w = size_word(sz)
    val () = ix_file_size_free(sz)
    val () = file_put(b, n, poff, plen, w, st, dver, sfirst, scnt)
    val () = bufn_set_len(b, 32 * n + 32)
    val @(times, m) = mtimes_room(times0, n, m0)
    val () = arrayptr_set_at_gint<llint>(times, n, mt)
    val () = ixf := IxFiles(b, n + 1, times, m)
in
    n
end
