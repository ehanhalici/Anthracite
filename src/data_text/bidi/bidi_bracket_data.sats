staload "data_text/source/text_source.sats"
staload "effect/need.sats"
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
    (* the door's reason: the reader's for a read error, IngressMalformed for bad data *)
    cause = IngressError
}

datavtype BracketLoad =
      BracketsLoaded of BidiBrackets
    | BracketsRejected of BracketError

fun bidi_brackets_load(input: TextFileResult):<1> BracketLoad
fun bidi_brackets_parse(source: !Buf):<1> BracketLoad
(* Slot of cp in the sorted table, ~1 when absent; a found slot is below the row count. *)
fn bidi_bracket_slot{c,n:nat | 12 * n <= c}(
    rows: !BufN(c),
    count: int(n),
    cp: int
):<1> [i:int | ~1 <= i; i < n] int(i)
fun bidi_bracket_row{c,n:nat | 12 * n <= c}{i:nat | i < n}(
    rows: !BufN(c),
    count: int(n),
    slot: int(i)
):<1> BracketInfo
fun bidi_bracket_info(data: !BidiBrackets, cp: int):<1> BracketInfo
fun bidi_brackets_dispose(data: BidiBrackets):<1> void
fun bidi_bracket_kind_of(code: int):<1> BracketKind
fun bidi_bracket_is_open(kind: BracketKind):<> bool
fun bidi_bracket_is_close(kind: BracketKind):<> bool
(* The canonical equivalent of a bracket scalar; a negative cp is no scalar and is logged and read as 0. *)
fun bidi_bracket_canonical(cp: int):<1> [r:nat] int(r)
