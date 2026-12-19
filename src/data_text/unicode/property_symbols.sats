staload "mem.sats"
staload "data_text/unicode/unicode_property.sats"

(* The symbol of the token at p of a line ending at endpos (p <= endpos); ~1 for none. *)
fn property_symbol_of{kind:int}{e,p:nat | p <= e}(
    domain: PropertyDomain(kind),
    b: !Buf,
    p: int(p),
    endpos: int(e)
):<1> [r:int | r >= ~1] int(r)
fn category_symbol_of{e,p:nat | p <= e}(
    b: !Buf,
    p: int(p),
    en: int(e)
):<1> [r:int | r >= ~1; r <= 29] int(r)
