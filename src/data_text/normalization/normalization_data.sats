staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"

(* Takes a structurally valid table, appends the dense row index and indexes it;
   rejected (and freed) when the header does not cover the buffer. *)
fun normalization_data_open(bytes: Buf, header: NormalizationHeader): NormalizationLoad
fun normalization_header(data: !NormalizationData): NormalizationHeader
(* The row and pair counts the table was opened with (the header's, proven natural). *)
fun normalization_row_total(data: !NormalizationData): [r:nat] int(r)
fun normalization_pair_total(data: !NormalizationData): [p:nat] int(p)
fun normalization_info(data: !NormalizationData, cp: int): NormalizationRow
(* Row i of the table; @(false, _) when i is outside [0, rows): the row is then meaningless. *)
fun normalization_row_at(data: !NormalizationData, i: int): @(bool, NormalizationRow)
(* Mapping word index; @(false, 0) when index is outside [0, mappings). *)
fun normalization_mapping_at(data: !NormalizationData, index: int): @(bool, int)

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
