staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"
(* Takes a structurally valid table, appends the dense row index and indexes it;
   rejected (and freed) when the header does not cover the buffer. *)
fun normalization_data_open(bytes: Buf, header: NormalizationHeader): NormalizationLoad
fun normalization_header(data: !NormalizationData): NormalizationHeader
fun normalization_info(data: !NormalizationData, cp: int): NormalizationRow
(* Row i of the table; i outside [0, rows) is a contract violation (aborts). *)
fun normalization_row_at(data: !NormalizationData, i: int): NormalizationRow
(* Index belongs to an already checked nonempty mapping span (aborts otherwise). *)
fun normalization_mapping(data: !NormalizationData, index: int): int
(* Field 0 (left), 1 (right) or 2 (composite) of pair i; aborts outside the table. *)
fun normalization_pair_field(data: !NormalizationData, i: int, field: int): int
fun normalization_compose_pair(data: !NormalizationData, left: int, right: int): int
fun normalization_dispose(data: NormalizationData): void
(* Contract check: the dense row index equals the binary search below UNICODE_DENSE_SCALARS. *)
fun normalization_dense_match(data: !NormalizationData): bool
