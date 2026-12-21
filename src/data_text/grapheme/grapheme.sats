staload "mem.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_db.sats"

datatype EmojiContext =
      EmojiNone
    | EmojiBase
    | EmojiJoiner

datatype ConjunctContext =
      ConjunctNone
    | ConjunctLinked

(* Only the parity of the run of regional indicators matters (GB12/GB13). *)
datatype GraphemeRegionalParity =
      GraphemeRegionalEven
    | GraphemeRegionalOdd

typedef GraphemeState = @{
    previous = GraphemeClass,
    regional = GraphemeRegionalParity,
    emoji = EmojiContext,
    conjunct = ConjunctContext
}

typedef GraphemeStep = @{
    boundary = bool,
    state = GraphemeState
}

fun grapheme_initial():<> GraphemeState
fun grapheme_step(db: !UnicodeDb, state: GraphemeState, cp: UnicodeScalar):<1> GraphemeStep
(* One byte per scalar boundary, including the start and end boundaries. *)
fn grapheme_boundaries{n:nat}(
    db: !UnicodeDb,
    text: !ScalarTextOf(n)
):<1> [c:nat | n + 1 <= c] BufN(c)
