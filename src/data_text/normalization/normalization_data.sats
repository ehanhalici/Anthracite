staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/normalization/normalization_types.sats"

(* Takes a table whose header is valid, copies its words once into the typed word array, appends
   the dense row index and indexes it; rejected (and freed) when a header count is negative
   (NormHeader) or the counts do not fit the buffer (NormLength). *)
fun normalization_data_open(bytes: Buf, header: NormalizationHeader): NormalizationLoad
fun normalization_header(data: !NormalizationData): NormalizationHeader
(* The row and pair counts the table was opened with (the header's, proven natural). *)
fun normalization_row_total(data: !NormalizationData): [r:nat | r <= SZ_MAX] int(r)
fun normalization_pair_total(data: !NormalizationData): [p:nat | p <= SZ_MAX] int(p)
(* The row of scalar cp: the table's row, or the leaf row when the table has none. *)
fun normalization_info_of{v:int}(data: !NormalizationData, cp: int(v)): NormalizationRow

(* The fields of scalar cp's row the engine reads, as stored (32-bit words: the range is in the
   type, so a comparison gives the index a use needs). *)
typedef NormalizationEntry = @{
    ccc = I32,
    kind = DecompositionKind,
    offset = I32,
    count = I32,
    canonical = I32,
    compatibility = I32
}

fun normalization_entry_of{v:int}(data: !NormalizationData, cp: int(v)): NormalizationEntry
fun normalization_entry(data: !NormalizationData, cp: int): NormalizationEntry
(* The same for a scalar handed in as a plain int (lifted once by the module's gate). *)
fun normalization_info(data: !NormalizationData, cp: int): NormalizationRow
(* Row i of the table; @(false, _) when i is outside [0, rows): the row is then meaningless. *)
fun normalization_row_at(data: !NormalizationData, i: int): @(bool, NormalizationRow)
(* The mapping word count of row i, as an index; ~1 when i is outside [0, rows) or the stored
   count is negative (no row of a valid table). *)
fun normalization_row_count(data: !NormalizationData, i: int): [k:int | k >= ~1] int(k)
(* Mapping word index (a scalar, never negative in a valid table); ~1 when index is outside
   [0, mappings) or the stored word is negative. *)
fun normalization_mapping_read(data: !NormalizationData, index: int): [v:int | v >= ~1] int(v)

typedef NormalizationPair = @{
    left = int,
    right = int,
    composite = int
}

(* Pair i (left, right, composite); @(false, _) when i is outside [0, pairs). *)
fun normalization_pair_at(data: !NormalizationData, i: int): @(bool, NormalizationPair)
(* Writes the n mapping words from word offset to stack words q..q+n-1, the last
   word first; false (nothing written) when the span is outside the mapping table. *)
fun normalization_push_mapping{c,sw,q,n:nat | 4 * sw <= c; q + n <= sw}(
    data: !NormalizationData,
    stack: !BufN(c),
    sw: int(sw),
    q: int(q),
    n: int(n),
    offset: int
): bool
(* The composite of the pair (Hangul or table); ~1 when the pair does not compose. *)
fun normalization_compose_pair(
    data: !NormalizationData,
    left: int,
    right: int
): [r:int | r >= ~1] int(r)
fun normalization_dispose(data: NormalizationData): void
(* Contract check: the dense row index equals the binary search below UNICODE_DENSE_SCALARS. *)
fun normalization_dense_match(data: !NormalizationData): bool
