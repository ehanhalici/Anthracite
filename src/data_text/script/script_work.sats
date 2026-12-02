staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/script/script_types.sats"

fun script_extensions_valid{c,n,m:nat | c <= SZ_MAX; 16 + 16 * n + 4 * m <= c}(
    b: !BufN(c),
    rows: int(n),
    total: int(m)
): bool
fun script_extensions_index{c,n:nat | c <= SZ_MAX; 16 + 16 * n <= c}(
    b: !BufN(c),
    count: int(n),
    cp: int
): [i:int | ~1 <= i; i < n] int(i)
