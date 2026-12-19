staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"

(* The raw table is read through its indexed view; c is its byte capacity. *)
(* All-zero (so invalid) when the buffer is shorter than the header. *)
fun normalization_header_read{c:nat}(bytes: !BufN(c)):<> NormalizationHeader
fun normalization_header_valid{c:nat}(bytes: !BufN(c), header: NormalizationHeader):<> bool
(* The rows of the opened table ascend by scalar with valid fields and mapping spans that tile the
   mapping words, and every mapping word is a scalar. The walk decodes each row, once, into the
   table's row array (every row read afterwards comes from it): a table it rejects is disposed
   with whatever it had decoded, and a table it accepts has every row decoded. *)
fun normalization_structure_valid(data: !NormalizationData):<1> bool
fun normalization_graph_valid(data: !NormalizationData):<1> bool
fun normalization_pairs_valid(data: !NormalizationData):<1> bool
