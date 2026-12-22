#define ATS_DYNLOADFLAG 0

staload "mem.sats"
staload "foundation/arith.sats"
#include "foundation/units.hats"

macdef MAX_INDEX_FILES = 20000
macdef MAX_INDEX_DEPTH = 12

(* What the catalog holds of a file: its path (path_length bytes at path_offset of the path pool),
   its size (~1 when unknown), its state and the document version and symbol range it was read
   with. *)
typedef IxFileRow = @{
    path_offset = Sz,
    path_length = Sz,
    size = [s:int | s >= ~1] int(s),
    state = Nat,
    doc_version = Nat,
    symbol_first = Nat,
    symbol_count = Nat
}

(* The file catalog: n records in arrays of m >= n slots. The modification time of every record
   is an llint beside the rows (the stat seconds as the system reports them, so a time past 2038
   is kept whole). A record id below n is a slot of both arrays. The bytes of the records stay a
   size (32 * n <= SZ_MAX), so a count of files fits every int computed from it. *)
datavtype IxFilesOf(n:int) =
    {m:nat | n <= m; 32 * n <= SZ_MAX}{l,t:addr} IxFiles(n) of (
        arrayptr(IxFileRow, l, m),
        arrayptr(llint, t, m),
        int(n),
        int(m)
    )

vtypedef IxFiles = [n:nat] IxFilesOf(n)

(* A file's size as the walk registers it: its bytes (the stat length, up to 2 GiB - 1), or
   unknown (the file is gone, or larger than that). Borrowed by the readers
   and writers below; ix_file_size_free and ix_file_add consume it. *)
datavtype FileSize =
    | SizeKnown of Nat
    | SizeUnknown of ()

fun ix_files_make():<1> IxFilesOf(0)
fun ix_files_free(files: IxFiles):<1> void
(* Forgets every record (the storage is kept). *)
fun ix_files_clear(files: &IxFiles >> _):<!wrt> void
fn ix_file_count{n:nat}(ixf: !IxFilesOf(n)):<!wrt> [32 * n <= SZ_MAX] int(n)
(* The record count as a plain int, for callers that hold the catalog in a record field. *)
fun ix_file_total(ixf: &IxFiles >> _):<1> [n:nat] int(n)
(* A record id read from stored data (any int, negative included): None when the catalog
   holds no such record, so the caller owns the miss. *)
fun ix_file_ix{n:nat}{f:int}(ixf: !IxFilesOf(n), fid: int(f)):<1> Option_vt(Ix(n))
fun ix_file_row{n:nat}{i:nat | i < n}(ixf: !IxFilesOf(n), fid: int(i)):<!wrt> IxFileRow
fun ix_file_set_state{n:nat}{i:nat | i < n}(ixf: !IxFilesOf(n), fid: int(i), state: Nat):<!wrt> void
fun ix_file_size_free(sz: FileSize):<> void
(* The size of record fid as it was written. *)
fun ix_file_size{n:nat}{i:nat | i < n}(ixf: !IxFilesOf(n), fid: int(i)):<!wrt> FileSize
fun ix_file_set_size{n:nat}{i:nat | i < n}(
    ixf: !IxFilesOf(n),
    fid: int(i),
    sz: !FileSize
):<!wrt> void
(* Whether record fid holds exactly this size. *)
fun ix_file_size_is{n:nat}{i:nat | i < n}(
    ixf: !IxFilesOf(n),
    fid: int(i),
    sz: !FileSize
):<!wrt> bool
(* The modification time of record fid as it was written. *)
fun ix_file_mtime{n:nat}{i:nat | i < n}(ixf: !IxFilesOf(n), fid: int(i)):<> llint
fun ix_file_set_mtime{n:nat}{i:nat | i < n}(ixf: !IxFilesOf(n), fid: int(i), mt: llint):<!wrt> void
(* Whether the catalog has room for one more record (its bytes stay a size). *)
fn ix_files_room{n:nat}(ixf: !IxFilesOf(n)):<!wrt> bool(32 * n + 32 <= SZ_MAX)
(* Appends a record and returns its id (the previous count). *)
fn ix_file_add{n:nat | 32 * n + 32 <= SZ_MAX}(
    ixf: &IxFilesOf(n) >> IxFilesOf(n + 1),
    poff: Sz,
    plen: Sz,
    sz: FileSize,
    mt: llint,
    st: Nat,
    dver: Nat,
    sfirst: Nat,
    scnt: Nat
):<1> int(n)
