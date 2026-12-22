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

(* The size a record holds for a file whose size is not known; ix_file_size reads it back as
   SizeUnknown. *)
macdef IX_SIZE_UNKNOWN = arith_neg(1)

(* Room for one record: the slots double when the records fill them. *)
macdef IX_FIRST_SLOTS = 1

macdef IX_EMPTY_ROW = @{
    path_offset = 0,
    path_length = 0,
    size = IX_SIZE_UNKNOWN,
    state = 0,
    doc_version = 0,
    symbol_first = 0,
    symbol_count = 0
}

implement ix_files_make() =
    IxFiles(
        mem_array_make_elt<IxFileRow>(i2sz(IX_FIRST_SLOTS), IX_EMPTY_ROW),
        mem_array_make_elt<llint>(i2sz(IX_FIRST_SLOTS), g0int2int_int_llint(0)),
        0,
        IX_FIRST_SLOTS
    )

implement ix_files_free(files) = let
    val+ ~IxFiles(rows, times, n, m) = files
    val () = mem_array_free<llint>(times, i2sz(m))
in
    mem_array_free<IxFileRow>(rows, i2sz(m))
end

implement ix_files_clear(files) = let
    val+ ~IxFiles(rows, times, n, m) = files
in
    files := IxFiles(rows, times, 0, m)
end

implement ix_file_count(ixf) = let
    val+ IxFiles(rows, times, n, m) = ixf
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

(* Record i < n <= m: a slot of both arrays. *)
implement ix_file_row(ixf, fid) = let
    val+ IxFiles(rows, times, n, m) = ixf
in
    arrayptr_get_at_gint<IxFileRow>(rows, fid)
end

fn row_put{n:nat}{i:nat | i < n}(ixf: !IxFilesOf(n), fid: int(i), row: IxFileRow):<!wrt> void = let
    val+ IxFiles(rows, times, n, m) = ixf
in
    arrayptr_set_at_gint<IxFileRow>(rows, fid, row)
end

implement ix_file_set_state(ixf, fid, state) = let
    val r = ix_file_row(ixf, fid)
in
    row_put(
        ixf,
        fid,
        @{
            path_offset = r.path_offset,
            path_length = r.path_length,
            size = r.size,
            state = state,
            doc_version = r.doc_version,
            symbol_first = r.symbol_first,
            symbol_count = r.symbol_count
        }
    )
end

(* A size as a record holds it. *)
fn size_word(sz: !FileSize):<> [s:int | s >= ~1] int(s) =
    case+ sz of
    | SizeKnown(bytes) => bytes
    | SizeUnknown() => IX_SIZE_UNKNOWN

implement ix_file_size_free(sz) =
    case+ sz of
    | ~SizeKnown(_) => ()
    | ~SizeUnknown() => ()

implement ix_file_size(ixf, fid) = let
    val r = ix_file_row(ixf, fid)
    val size = r.size
in
    if size >= 0 then
        SizeKnown(size)
    else
        SizeUnknown()
end

implement ix_file_set_size(ixf, fid, sz) = let
    val r = ix_file_row(ixf, fid)
in
    row_put(
        ixf,
        fid,
        @{
            path_offset = r.path_offset,
            path_length = r.path_length,
            size = size_word(sz),
            state = r.state,
            doc_version = r.doc_version,
            symbol_first = r.symbol_first,
            symbol_count = r.symbol_count
        }
    )
end

implement ix_file_size_is(ixf, fid, sz) = let
    val r = ix_file_row(ixf, fid)
in
    r.size = size_word(sz)
end

implement ix_file_mtime(ixf, fid) = let
    val+ IxFiles(rows, times, n, m) = ixf
in
    arrayptr_get_at_gint<llint>(times, fid)
end

implement ix_file_set_mtime(ixf, fid, mt) = let
    val+ IxFiles(rows, times, n, m) = ixf
in
    arrayptr_set_at_gint<llint>(times, fid, mt)
end

implement ix_files_room(ixf) = 32 * ix_file_count(ixf) + 32 <= SZ_MAX_VALUE

(* The arrays with a free slot for record n: as they are while n < m, else grown to 2 * n + 1
   slots (32 * n + 32 <= SZ_MAX keeps the count far inside an int). *)
fn file_slots{l,t:addr}{n,m:nat | n <= m; 32 * n + 32 <= SZ_MAX}(
    rows: arrayptr(IxFileRow, l, m),
    times: arrayptr(llint, t, m),
    n: int(n),
    m: int(m)
):<1> [l2,t2:addr][k:int | n < k] @(arrayptr(IxFileRow, l2, k), arrayptr(llint, t2, k), int(k)) =
    if n < m then
        @(rows, times, m)
    else let
        val slots = 2 * n + 1
        val rows2 = mem_array_grow<IxFileRow>(rows, i2sz(m), i2sz(slots), IX_EMPTY_ROW)
        val times2 = mem_array_grow<llint>(times, i2sz(m), i2sz(slots), g0int2int_int_llint(0))
    in
        @(rows2, times2, slots)
    end

implement ix_file_add(ixf, poff, plen, sz, mt, st, dver, sfirst, scnt) = let
    val+ ~IxFiles(rows0, times0, n, m0) = ixf
    val size = size_word(sz)
    val () = ix_file_size_free(sz)
    val @(rows, times, m) = file_slots(rows0, times0, n, m0)
    val () = arrayptr_set_at_gint<IxFileRow>(
        rows,
        n,
        @{
            path_offset = poff,
            path_length = plen,
            size = size,
            state = st,
            doc_version = dver,
            symbol_first = sfirst,
            symbol_count = scnt
        }
    )
    val () = arrayptr_set_at_gint<llint>(times, n, mt)
    val () = ixf := IxFiles(rows, times, n + 1, m)
in
    n
end
