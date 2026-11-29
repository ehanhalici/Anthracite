#define ATS_DYNLOADFLAG 0

staload "mem.sats"
#include "foundation/units.hats"

macdef IX_FILE_STRIDE = 8
macdef IX_FILE_BYTES = IX_FILE_STRIDE * WORD32_BYTES
macdef IX_F_PATHOFF = 0
macdef IX_F_PATHLEN = 1
macdef IX_F_SIZE = 2
macdef IX_F_MTIME = 3
macdef IX_F_STATE = 4
macdef IX_F_DOCVER = 5
macdef IX_F_SYMFIRST = 6
macdef IX_F_SYMCOUNT = 7

macdef IX_SYM_STRIDE = 8
macdef IX_SYM_BYTES = IX_SYM_STRIDE * WORD32_BYTES
macdef IX_S_FILE = 0
macdef IX_S_KIND = 1
macdef IX_S_START = 2
macdef IX_S_END = 3
macdef IX_S_LINE = 4
macdef IX_S_TEXTOFF = 5
macdef IX_S_TEXTLEN = 6
macdef IX_S_AUX = 7

macdef BLOOM_BYTES_PER_FILE = 256
macdef BLOOM_BITS_PER_FILE = BLOOM_BYTES_PER_FILE * BYTE_BITS

macdef MAX_INDEX_FILES = 20000
macdef MAX_INDEX_DEPTH = 12
macdef MAX_HITS_PER_FILE = 8
macdef MAX_SEARCH_HITS = 200

macdef IX_JUMP_STRIDE = 3
macdef IX_J_FILE = 0
macdef IX_J_LINE = 1
macdef IX_J_COL = 2

(* The file catalog: n records of IX_FILE_STRIDE = 8 words (32 bytes) inside the
   capacity c, checked once where the table grows. A record id below n makes
   every field read and write a proven access. *)
datavtype IxFilesOf(n:int) =
    {c:nat | 32 * n <= c} IxFiles(n) of (BufN(c), int(n))

vtypedef IxFiles = [n:nat] IxFilesOf(n)

fun ix_files_make(): IxFilesOf(0)
fun ix_files_free(files: IxFiles): void
(* Forgets every record (the storage is kept). *)
fun ix_files_clear(files: &IxFiles >> _): void
fun ix_file_count{n:nat}(ixf: !IxFilesOf(n)): int(n)
(* The record count as a plain int, for callers that hold the catalog in a record field. *)
fun ix_file_total(ixf: &IxFiles >> _): [n:nat] int(n)
(* A record id read from stored data, parsed once: None when the catalog holds
   no such record, so the caller owns the miss. *)
fun ix_file_ix{n:nat}(ixf: !IxFilesOf(n), fid: int): Option_vt(Ix(n))
(* A stored word as it was written (a size, a time, an offset, a state): no range is claimed. *)
fun ix_file_get{n:nat}{i,f:nat | i < n; f < 8}(ixf: !IxFilesOf(n), fid: int(i), field: int(f)): int
fun ix_file_set{n:nat}{i,f:nat | i < n; f < 8}(
    ixf: !IxFilesOf(n),
    fid: int(i),
    field: int(f),
    v: int
): void
(* Appends a record and returns its id (the previous count). *)
fun ix_file_add(
    ixf: &IxFiles >> _,
    poff: int,
    plen: int,
    sz: int,
    mt: int,
    st: int,
    dver: int,
    sfirst: int,
    scnt: int
): [id:nat] int(id)

(* The number of symbol records (IX_SYM_BYTES each) in the table. *)
fun ix_sym_count(ixs: !Buf): [n:nat] int(n)
fun ix_sym_add(
    ixs: &Buf >> _,
    fid: int,
    kind: int,
    st: int,
    en: int,
    line: int,
    toff: int,
    tlen: int,
    aux: int
): [id:nat] int(id)

fun ix_bloom_ensure(ixb: &Buf >> _, nfiles: int): void
(* The filter of file fid holds BLOOM_BYTES_PER_FILE bytes. true when the bits were
   stored; false when the filter has no bytes for that file (the file is then
   never excluded by ix_bloom_test_trigram). *)
fun ix_bloom_set_trigram(ixb: &Buf >> _, fid: int, b0: int, b1: int, b2: int): bool
(* false only when the filter proves the file does not hold the trigram; true
   when it may, and also when the filter has no bytes for the file (nothing to
   exclude it with). *)
fun ix_bloom_test_trigram(ixb: &Buf >> _, fid: int, b0: int, b1: int, b2: int): bool
