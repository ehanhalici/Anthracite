staload "mem.sats"

fn line_symbol_of{e,p:nat | p <= e}(
    b: !Buf,
    p: int(p),
    en: int(e)
):<1> [r:int | r >= ~1; r <= 48] int(r)
fn east_asian_symbol_of{e,p:nat | p <= e}(
    b: !Buf,
    p: int(p),
    en: int(e)
):<1> [r:int | r >= ~1; r <= 5] int(r)
