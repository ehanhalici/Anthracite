staload "data_text/source/text_source.sats"
staload "mem.sats"
staload "foundation/arith.sats"

datatype BracketKind =
      NoBracket
    | OpenBracket
    | CloseBracket

typedef BracketInfo = @{
    kind = BracketKind,
    paired = int
}

(* n rows of 3 words (scalar, paired scalar, kind) in a buffer whose capacity
   c covers them (c is a size), so lookups read at proven offsets. *)
datavtype BidiBrackets =
    {c,n:nat | 12 * n <= c; c <= SZ_MAX} BidiBrackets of (BufN(c), int(n))

datatype BracketFailure =
      BracketIo
    | BracketData

typedef BracketError = @{
    failure = BracketFailure,
    code = int
}

datavtype BracketLoad =
      BracketsLoaded of BidiBrackets
    | BracketsRejected of BracketError

fun bidi_brackets_load(input: TextFileResult): BracketLoad
fun bidi_brackets_parse(source: !Buf): BracketLoad
(* Slot of cp in the sorted table, ~1 when absent; a found slot is below the row count. *)
fun bidi_bracket_slot{c,n:nat | 12 * n <= c}(
    rows: !BufN(c),
    count: int(n),
    cp: int
): [i:int | ~1 <= i; i < n] int(i)
fun bidi_bracket_row{c,n:nat | 12 * n <= c}{i:nat | i < n}(
    rows: !BufN(c),
    count: int(n),
    slot: int(i)
): BracketInfo
fun bidi_bracket_info(data: !BidiBrackets, cp: int): BracketInfo
(* Slot of cp in the table, ~1 when cp is no bracket row. *)
fun bidi_bracket_index(data: !BidiBrackets, cp: int): [i:int | i >= ~1] int(i)
fun bidi_brackets_dispose(data: BidiBrackets): void
fun bidi_bracket_kind_of(code: int):<> BracketKind
fun bidi_bracket_kind_code(kind: BracketKind):<> [c:nat | c <= 2] int(c)
fun bidi_bracket_is_open(kind: BracketKind):<> bool
fun bidi_bracket_is_close(kind: BracketKind):<> bool
(* The canonical equivalent of a bracket scalar; a negative cp is no scalar and is logged and read as 0. *)
fun bidi_bracket_canonical(cp: int): [r:nat] int(r)
