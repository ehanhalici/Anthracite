staload "foundation/arith.sats"
staload "data_text/line_break/line_types.sats"

fun line_state_initial():<> LineState
fun line_state_advance{i:nat | i < SZ_MAX}(
    state: LineState,
    token: LineToken,
    index: int(i)
):<> LineState
fun line_context_make{cap:nat}{i:nat | i < SZ_MAX}(
    tokens: !LineTokensOf(cap),
    index: int(i),
    state: LineState
):<1> LineContext
