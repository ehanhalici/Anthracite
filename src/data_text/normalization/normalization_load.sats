staload "data_text/source/text_source.sats"
staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"

fun normalization_load(input: TextFileResult):<1> NormalizationLoad
fun normalization_parse(bytes: Buf):<1> NormalizationLoad
