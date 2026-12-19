staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_bounds.sats"

(* Takes a table whose header is valid, copies its words once into the typed word array, appends
   the dense row index and indexes it, and makes the row array (r default rows, filled by
   normalization_structure_valid); rejected (and freed) when a header count is negative
   (NormHeader) or the counts do not fit the buffer (NormLength). *)
fun normalization_data_open(bytes: Buf, header: NormalizationHeader):<1> NormalizationLoad
fun normalization_header(data: !NormalizationData):<> NormalizationHeader
(* The row and pair counts the table was opened with (the header's, proven natural). *)
fn normalization_row_total(data: !NormalizationData):<> [r:nat | r <= SZ_MAX] int(r)
fn normalization_pair_total(data: !NormalizationData):<> [p:nat | p <= SZ_MAX] int(p)
(* The row of scalar cp: the table's row, or the leaf row when the table has none. *)
fun normalization_info_of{v:int}(data: !NormalizationData, cp: int(v)):<1> NormalizationRow

(* The fields of scalar cp's row the engine reads, as the row has them. *)
typedef NormalizationEntry = @{
    ccc = NormCcc,
    kind = DecompositionKind,
    offset = Sz,
    count = Sz,
    canonical = NormCount,
    compatibility = NormCount
}

fun normalization_entry_of{v:int}(data: !NormalizationData, cp: int(v)):<1> NormalizationEntry
(* normalization_info_of for a scalar handed in as a plain int (lifted once by the module's gate). *)
fun normalization_info(data: !NormalizationData, cp: int):<1> NormalizationRow
(* Row i of the table; @(false, _) when i is outside [0, rows): the row is then meaningless. *)
fun normalization_row_at{k:int}(
    data: !NormalizationData,
    i: int(k)
):<!wrt> @(bool, NormalizationRow)
(* Mapping word index (a scalar, never negative in a valid table); ~1 when index is outside
   [0, mappings) or the stored word is negative. *)
fn normalization_mapping_read{k:int}(
    data: !NormalizationData,
    index: int(k)
):<> [v:int | v >= ~1] int(v)

typedef NormalizationPair = @{
    left = I32,
    right = I32,
    composite = I32
}

(* Pair i (left, right, composite); @(false, _) when i is outside [0, pairs). *)
fun normalization_pair_at{k:int}(data: !NormalizationData, i: int(k)):<> @(bool, NormalizationPair)
(* Writes the n mapping words from word offset to stack words q..q+n-1, the last
   word first; false (nothing written) when the span is outside the mapping table. *)
fun normalization_push_mapping{c,sw,q,n:nat | 4 * sw <= c; q + n <= sw}(
    data: !NormalizationData,
    stack: !BufN(c),
    sw: int(sw),
    q: int(q),
    n: int(n),
    offset: Sz
):<!wrt> bool
(* The composite of the pair (Hangul or table); ~1 when the pair does not compose. *)
fn normalization_compose_pair_of{l,r:int}(
    data: !NormalizationData,
    left: int(l),
    right: int(r)
):<1> [c:int | c >= ~1] int(c)
(* The same for a pair handed in as plain ints (lifted once by the module's gate). *)
fn normalization_compose_pair(
    data: !NormalizationData,
    left: int,
    right: int
):<1> [r:int | r >= ~1] int(r)
fun normalization_dispose(data: NormalizationData):<1> void
(* Contract check: the dense row index equals the binary search below UNICODE_DENSE_SCALARS. *)
fun normalization_dense_match(data: !NormalizationData):<1> bool
