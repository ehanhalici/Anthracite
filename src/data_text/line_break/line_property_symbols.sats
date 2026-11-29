staload "mem.sats"

fun line_symbol_of(b: !Buf, p: int, en: int): [r:int | r >= ~1; r <= 48] int(r)
fun east_asian_symbol_of(b: !Buf, p: int, en: int): [r:int | r >= ~1; r <= 5] int(r)
