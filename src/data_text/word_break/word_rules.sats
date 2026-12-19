staload "data_text/word_break/word_types.sats"

fun word_groups_join(state: WordState, current: WordKind):<> bool
fun word_bridges_join(state: WordState, current: WordKind, following: WordKind):<> bool
