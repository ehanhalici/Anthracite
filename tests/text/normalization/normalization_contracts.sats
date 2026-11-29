staload "data_text/normalization/normalization_types.sats"

fun normalization_source_contracts(): [ne:nat] int(ne)
fun normalization_provenance_contracts(data: !NormalizationData): [ne:nat] int(ne)
fun normalization_blob_contracts(path: string): [ne:nat] int(ne)
