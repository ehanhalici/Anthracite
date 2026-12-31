(* The text a keyboard outside the program sees and changes: that of a phone, which corrects and completes words, wants
   to know what is around the caret. It is shown a window of the text the caret is in, and holds a copy of it; what it
   changes there comes back as an edit of that window (win/system_news.sats NewsEdit). Every position is in bytes from
   the start of the window. Pure: no window system. *)
staload "mem.sats"
staload "foundation/arith.sats"

(* Where the caret is. *)
datatype FieldKind =
    (* nowhere a text can be typed *)
    | FieldNone
    (* in a note *)
    | FieldNote
    (* in a text of one line *)
    | FieldLine

fun is_field(a: FieldKind, b: FieldKind):<> bool
fun field_kind_code(kind: FieldKind):<> [c:nat | c <= 2] int(c)

(* A change the keyboard made: the bytes [start, finish) are another text now, and the selection goes from anchor to the
   caret in what came of it. turn: of which showing (TextField) it is one. *)
typedef FieldEdit = @{
    turn = Nat,
    start = Sz,
    finish = Sz,
    anchor = Sz,
    caret = Sz
}

(* What the keyboard has now: what it was shown last, with its own edits since. *)
vtypedef TextField = @{
    kind = FieldKind,
    (* counts the showings, so that an edit of what the program has changed since is known as one *)
    turn = Nat,
    (* where the window starts in the text *)
    at = Sz,
    anchor = Sz,
    caret = Sz,
    text = Buf
}

fun text_field_none():<1> TextField
fun text_field_free(field: TextField):<1> void

(* A window of a text and the selection in it. When so much is selected that nothing is shown, the
   window is empty, and what is typed takes the place of the selection. *)
typedef FieldPlace = @{
    at = Sz,
    anchor = Sz,
    caret = Sz
}

fun field_place_none():<> FieldPlace

(* The keyboard has this already. *)
fun field_is_shown{n:nat}(
    field: &TextField,
    kind: FieldKind,
    place: FieldPlace,
    text: !BufN(n)
):<> bool

(* The keyboard is shown this from now on. *)
fun field_shown(field: &TextField >> _, kind: FieldKind, place: FieldPlace, text: Buf):<1> void

datatype EditAnswer =
    | EditTaken
    (* of an older showing: the program changed the text meanwhile, and has shown it *)
    | EditStale
    (* none an honest keyboard makes: a position outside the window or inside a character *)
    | EditNonsense

(* The edit is of what the keyboard has, and is in it from now on. *)
fun field_edited{n:nat}(field: &TextField >> _, edit: FieldEdit, text: !BufN(n)):<1> EditAnswer

(* ---- The window ---- *)

(* The selection [lo, hi) of a text of n bytes is shown with this much on either side, in a window of at most
   FIELD_ROOM bytes. *)
stadef FIELD_REACH = 2048
stadef FIELD_ROOM = 12288

macdef FIELD_REACH = 2048
macdef FIELD_ROOM = 12288

typedef FieldWindow(n:int,lo:int,hi:int) = [a,e:nat | a <= lo; hi <= e; e <= n] @{
    start = int(a),
    finish = int(e)
}

(* The window that is shown already, len bytes from at on, while the selection is well inside it; else a new one around the
   selection, whose ends the caller moves to the start of a character. *)
fun field_window{n:nat | n <= SZ_MAX}{lo,hi:nat | lo <= hi; hi <= n}(
    n: int(n),
    lo: int(lo),
    hi: int(hi),
    at: Nat,
    len: Nat
):<> FieldWindow(n, lo, hi)
