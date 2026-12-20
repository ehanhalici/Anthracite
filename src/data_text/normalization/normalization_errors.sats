staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"
staload "effect/need.sats"

(* A table the reader could not give (its reason), and a table that failed a check. *)
fun NormIo(cause: IngressError):<> NormalizationLoadError
fun NormTable(error: NormalizationError):<> NormalizationLoadError
fun NormHeader():<> NormalizationError
fun NormRanges():<> NormalizationError
fun NormGraph():<> NormalizationError
fun NormSource():<> NormalizationError
fun NormLength():<> NormalizationError
fun NormInternal(code: int):<> NormalizationError
