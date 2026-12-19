staload "foundation/arith.sats"
staload "data_text/line_break/line_types.sats"

fun line_tokens_make{cap:nat | 4 * cap <= SZ_MAX}(capacity: int(cap)):<1> LineTokensOf(cap)
(* Token index of the text, read from source scalar source. *)
fun line_tokens_put{cap,i,s:nat | i < cap; s <= cap}(
    tokens: !LineTokensOf(cap),
    index: int(i),
    token: LineToken,
    source: int(s)
):<1> void
fun line_tokens_mark{cap,i:nat | i < cap}(
    tokens: !LineTokensOf(cap),
    index: int(i),
    zwj: bool
):<1> void
(* The token at index; LMissing outside the written tokens (the context of the first and last
   tokens looks past them). *)
fun line_tokens_get{cap:nat}{i:int}(tokens: !LineTokensOf(cap), index: int(i)):<1> LineToken
(* The source scalar of a token slot below cap: a slot of the text's map. *)
fun line_tokens_source{cap,i:nat | i < cap}(
    tokens: !LineTokensOf(cap),
    index: int(i)
):<1> natLte(cap)
fn line_tokens_count{cap:nat}(tokens: !LineTokensOf(cap)):<!wrt> [n:nat | n <= cap] int(n)
fun line_tokens_finish{cap,n:nat | n <= cap}(
    tokens: LineTokensOf(cap),
    count: int(n)
):<!wrt> LineTokensOf(cap)
fun line_tokens_dispose(tokens: LineTokens):<1> void
fun line_missing():<!wrt> LineToken
