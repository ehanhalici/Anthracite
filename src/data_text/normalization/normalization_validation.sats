staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"

(* The raw table is read through its indexed view; c is its byte capacity. *)
(* All-zero (so invalid) when the buffer is shorter than the header. *)
fun normalization_header_read{c:nat}(bytes: !BufN(c)): NormalizationHeader
fun normalization_header_valid{c:nat}(bytes: !BufN(c), header: NormalizationHeader): bool
fun normalization_structure_valid{c:nat}(bytes: !BufN(c), header: NormalizationHeader): bool
fun normalization_graph_valid(data: !NormalizationData): bool
fun normalization_pairs_valid(data: !NormalizationData): bool
