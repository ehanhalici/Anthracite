staload "data_text/line_break/line_types.sats"

fun line_tokens_make{cap:nat}(capacity: int(cap)): LineTokensOf(cap)
fun line_tokens_put{cap,i:nat | i < cap}(
    tokens: !LineTokensOf(cap),
    index: int(i),
    token: LineToken
): void
fun line_tokens_mark{cap,i:nat | i < cap}(
    tokens: !LineTokensOf(cap),
    index: int(i),
    zwj: bool
): void
fun line_tokens_get(tokens: !LineTokens, index: int): LineToken
fun line_tokens_count(tokens: !LineTokens): [n:nat] int(n)
fun line_tokens_finish{cap,n:nat | n <= cap}(
    tokens: LineTokensOf(cap),
    count: int(n)
): LineTokensOf(cap)
fun line_tokens_dispose(tokens: LineTokens): void
fun line_missing(): LineToken
