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
macdef IX_F_MTIME = 3
macdef IX_F_STATE = 4
macdef IX_F_DOCVER = 5
macdef IX_F_SYMFIRST = 6
macdef IX_F_SYMCOUNT = 7

macdef IX_SYM_STRIDE = 8
(* IX_SYM_STRIDE words of WORD32_BYTES. *)
macdef IX_SYM_BYTES = 32
macdef IX_S_FILE = 0
macdef IX_S_KIND = 1
macdef IX_S_START = 2
macdef IX_S_END = 3
macdef IX_S_LINE = 4
macdef IX_S_TEXTOFF = 5
macdef IX_S_TEXTLEN = 6
macdef IX_S_AUX = 7

macdef BLOOM_BYTES_PER_FILE = 256
(* BLOOM_BYTES_PER_FILE bytes of BYTE_BITS bits. *)
macdef BLOOM_BITS_PER_FILE = 2048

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
   every field read and write a proven access. The capacity is a size (c <= SZ_MAX, the
   bound bufn_reserve states where the table grows), so the record count n is below
   SZ_MAX / 32 and the word number 8 * i + f of a field fits an int. *)
datavtype IxFilesOf(n:int) =
    {c:nat | 32 * n <= c; c <= SZ_MAX} IxFiles(n) of (BufN(c), int(n))

vtypedef IxFiles = [n:nat] IxFilesOf(n)

fun ix_files_make(): IxFilesOf(0)
fun ix_files_free(files: IxFiles): void
(* Forgets every record (the storage is kept). *)
fun ix_files_clear(files: &IxFiles >> _): void
fun ix_file_count{n:nat}(ixf: !IxFilesOf(n)): [32 * n <= SZ_MAX] int(n)
(* The record count as a plain int, for callers that hold the catalog in a record field. *)
fun ix_file_total(ixf: &IxFiles >> _): [n:nat] int(n)
(* A record id read from stored data, parsed once: None when the catalog holds
   no such record, so the caller owns the miss. *)
fun ix_file_ix{n:nat}(ixf: !IxFilesOf(n), fid: int): Option_vt(Ix(n))
(* A stored word as it was written (a size, a time, an offset, a state): no range is claimed
   beyond the 32-bit word itself. *)
fun ix_file_get{n:nat}{i,f:nat | i < n; f < 8}(ixf: !IxFilesOf(n), fid: int(i), field: int(f)): I32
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
): [id:nat | 32 * id + 32 <= SZ_MAX] int(id)

(* The number of symbol records (IX_SYM_BYTES each) in the table. *)
fun ix_sym_count(ixs: !Buf): [n:nat | 32 * n <= SZ_MAX] int(n)
(* Appends a symbol record (nothing refers to a symbol by its id). *)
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
): void

(* The filters of at most BLOOM_FILES_MAX files fit a size (256 bytes each). *)
stadef BLOOM_FILES_MAX = 4194303
(* A byte of a trigram. *)
typedef TrigramByte = [v:nat | v < 256] int(v)

(* The filter holds BLOOM_BYTES_PER_FILE bytes for each of the first nfiles files. *)
fun ix_bloom_ensure{n:nat | n <= BLOOM_FILES_MAX}(ixb: &Buf >> _, nfiles: int(n)): void
(* The filter of file fid holds BLOOM_BYTES_PER_FILE bytes. true when the bits were
   stored; false when the filter has no bytes for that file (the file is then
   never excluded by ix_bloom_test_trigram). *)
fun ix_bloom_set_bytes{f:nat}(
    ixb: &Buf >> _,
    fid: int(f),
    b0: TrigramByte,
    b1: TrigramByte,
    b2: TrigramByte
): bool
(* false only when the filter proves the file does not hold the trigram; true
   when it may, and also when the filter has no bytes for the file (nothing to
   exclude it with). *)
fun ix_bloom_test_bytes{f:nat}(
    ixb: &Buf >> _,
    fid: int(f),
    b0: TrigramByte,
    b1: TrigramByte,
    b2: TrigramByte
): bool
(* The same over plain ints (tests/memory): a component outside 0..255 is no byte of a
   trigram, so nothing is stored (false) and the file is not excluded (true); a negative fid
   names no filter (the same answers). *)
fun ix_bloom_set_trigram{f:int}(ixb: &Buf >> _, fid: int(f), b0: int, b1: int, b2: int): bool
fun ix_bloom_test_trigram{f:int}(ixb: &Buf >> _, fid: int(f), b0: int, b1: int, b2: int): bool
