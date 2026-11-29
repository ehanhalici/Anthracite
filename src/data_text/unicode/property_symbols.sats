staload "mem.sats"
staload "data_text/unicode/unicode_property.sats"

fun property_symbol_of{kind:int}(
    domain: PropertyDomain(kind),
    b: !Buf,
    p: int,
    endpos: int
): [r:int | r >= ~1] int(r)
fun category_symbol_of(b: !Buf, p: int, en: int): [r:int | r >= ~1; r <= 29] int(r)
