#define ATS_DYNLOADFLAG 0

staload "mem.sats"
staload "foundation/arith.sats"
#include "foundation/units.hats"

macdef IX_FILE_STRIDE = 8
(* IX_FILE_STRIDE words of WORD32_BYTES: a literal, so a strict unit expands no checked product. *)
macdef IX_FILE_BYTES = 32
macdef IX_F_PATHOFF = 0
macdef IX_F_PATHLEN = 1
macdef IX_F_SIZE = 2
(* The word a record holds for a file whose size is not known (the catalog lives in memory
   only, no stored form outside this process); ix_file_size reads it back as SizeUnknown. *)
macdef IX_SIZE_UNKNOWN_WORD = ~1
(* Word 3 is unused: the modification time is the 64-bit column beside the words. *)
macdef IX_F_STATE = 4
macdef IX_F_DOCVER = 5
macdef IX_F_SYMFIRST = 6
macdef IX_F_SYMCOUNT = 7

macdef MAX_INDEX_FILES = 20000
macdef MAX_INDEX_DEPTH = 12

(* The file catalog: n records of IX_FILE_STRIDE = 8 words (32 bytes) inside the
   capacity c, checked once where the table grows. A record id below n makes
   every field read and write a proven access. The capacity is a size (c <= SZ_MAX, the
   bound bufn_reserve states where the table grows), so the record count n is below
   SZ_MAX / 32 and the word number 8 * i + f of a field fits an int. Beside the words, the
   modification time of every record is an llint (the stat seconds as the system reports
   them, so a time past 2038 is kept whole), in an array of m >= n slots. *)
datavtype IxFilesOf(n:int) =
    {c,m:nat | 32 * n <= c; c <= SZ_MAX; n <= m}{l:addr} IxFiles(n) of (
        BufN(c),
        int(n),
        arrayptr(llint, l, m),
        int(m)
    )

vtypedef IxFiles = [n:nat] IxFilesOf(n)

(* A file's size as the walk registers it: its bytes (the stat length, up to 2 GiB - 1), or
   unknown (the file is gone, or larger than that). Borrowed by the readers
   and writers below; ix_file_size_free and ix_file_add consume it. *)
datavtype FileSize =
    | SizeKnown of int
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
(* A stored word as it was written (a size, a time, an offset, a state): no range is claimed
   beyond the 32-bit word itself. *)
fun ix_file_get{n:nat}{i,f:nat | i < n; f < 8}(
    ixf: !IxFilesOf(n),
    fid: int(i),
    field: int(f)
):<!wrt> I32
fun ix_file_set{n:nat}{i,f:nat | i < n; f < 8}(
    ixf: !IxFilesOf(n),
    fid: int(i),
    field: int(f),
    v: int
):<!wrt> void
fun ix_file_size_free(sz: FileSize):<> void
(* The size of record fid as it was written: a negative word reads as unknown. *)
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
(* Appends a record and returns its id (the previous count). *)
fn ix_file_add(
    ixf: &IxFiles >> _,
    poff: int,
    plen: int,
    sz: FileSize,
    mt: llint,
    st: int,
    dver: int,
    sfirst: int,
    scnt: int
):<1> [id:nat | 32 * id + 32 <= SZ_MAX] int(id)
