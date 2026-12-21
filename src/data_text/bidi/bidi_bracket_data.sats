staload "data_text/source/text_source.sats"
staload "effect/need.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_scalar.sats"

datatype BracketKind =
      NoBracket
    | OpenBracket
    | CloseBracket

typedef BracketInfo = @{
    kind = BracketKind,
    paired = UnicodeScalar
}

(* The kind of a row, as the table stores it: 1 open, 2 close. *)
typedef BracketCode = [k:int | 1 <= k; k <= 2] int(k)

(* A row: a bracket scalar, its pair and its kind. *)
typedef BracketRow = @{
    cp = UnicodeScalar,
    paired = UnicodeScalar,
    kind = BracketCode
}

(* n rows sorted by scalar (at least one) in a typed column of c places, c kept for its release. *)
datavtype BidiBracketsOf(n:int) =
    | {c:int | 0 < n; n <= c; 12 * c <= SZ_MAX}{l:addr} BidiBrackets(n) of (
          arrayptr(BracketRow, l, c),
          int(c),
          int(n)
      )

vtypedef BidiBrackets = [n:nat] BidiBracketsOf(n)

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
fun bidi_bracket_count{n:nat}(data: !BidiBracketsOf(n)):<> [0 < n; 12 * n <= SZ_MAX] int(n)
(* Slot of cp in the sorted table, ~1 when absent; a found slot is below the row count. *)
fun bidi_bracket_slot{n:nat}(
    data: !BidiBracketsOf(n),
    cp: UnicodeScalar
):<1> [i:int | ~1 <= i; i < n] int(i)
(* Row slot of the table as it is stored. *)
fun bidi_bracket_at{n,i:nat | i < n}(data: !BidiBracketsOf(n), slot: int(i)):<> BracketRow
fun bidi_bracket_row{n,i:nat | i < n}(data: !BidiBracketsOf(n), slot: int(i)):<> BracketInfo
fun bidi_bracket_info(data: !BidiBrackets, cp: UnicodeScalar):<1> BracketInfo
fun bidi_brackets_dispose(data: BidiBrackets):<1> void
fun bidi_bracket_is_open(kind: BracketKind):<> bool
fun bidi_bracket_is_close(kind: BracketKind):<> bool
(* The canonical equivalent of a bracket scalar. *)
fun bidi_bracket_canonical(cp: UnicodeScalar):<> UnicodeScalar
