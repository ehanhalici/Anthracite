staload "mem.sats"
datatype BracketKind = NoBracket | OpenBracket | CloseBracket
typedef BracketInfo = @{kind=BracketKind, paired=int}
(* n rows of 3 words (scalar, paired scalar, kind) in a buffer whose capacity
   c covers them, so lookups read at proven offsets. *)
datavtype BidiBrackets = {c,n:nat | 12*n <= c} BidiBrackets of (BufN(c), int(n))
datatype BracketFailure = BracketIo | BracketData
typedef BracketError = @{failure=BracketFailure,code=int}
datavtype BracketLoad = BracketsLoaded of BidiBrackets | BracketsRejected of BracketError
fun bidi_brackets_load(path: string): BracketLoad
fun bidi_brackets_parse(source: !Buf): BracketLoad
fun bidi_bracket_info(data: !BidiBrackets, cp: int): BracketInfo
fun bidi_bracket_index(data: !BidiBrackets, cp: int): int
fun bidi_brackets_dispose(data: BidiBrackets): void
fun bidi_bracket_kind_of(code: int): BracketKind
fun bidi_bracket_kind_code(kind: BracketKind): int
fun bidi_bracket_is_open(kind: BracketKind): bool
fun bidi_bracket_is_close(kind: BracketKind): bool
fun bidi_bracket_canonical(cp: int): int
