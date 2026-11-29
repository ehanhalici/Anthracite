staload "data_text/source/text_source.sats"
staload "mem.sats"
staload "data_text/unicode/unicode_property.sats"

fun property_source_read{kind:int}(
    domain: PropertyDomain(kind),
    input: TextFileResult,
    dense: &Buf
): bool
