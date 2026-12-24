(* The selection as X11 programs ask for it: the forms it is offered in, what each request is answered
   with, and how much of a property is the text that was asked for. Pure: no window, no Xlib. *)
staload "mem.sats"
staload "foundation/arith.sats"

(* The atoms of the forms, the server's numbers of their names. *)
typedef FormAtoms = @{
    (* TARGETS: which forms there are *)
    targets = ulint,
    (* TIMESTAMP: since when *)
    timestamp = ulint,
    (* UTF8_STRING, the form this program asks for itself *)
    utf8 = ulint,
    (* STRING, which every server numbers alike *)
    latin = ulint,
    (* TEXT *)
    text = ulint,
    (* text/plain, and the two spellings of it that name the encoding *)
    plain = ulint,
    plain_lower = ulint,
    plain_upper = ulint,
    (* image/png *)
    png = ulint
}

(* What the contents are: a PNG image is offered as one and nothing else, all else as text. *)
datatype SelectionContents =
    | ContentsText
    | ContentsPng

fun x11_contents_of(data: !Buf):<> SelectionContents

(* What a request is answered with. *)
datatype SelectionAnswer =
    (* the forms there are (x11_forms_of) *)
    | AnswerForms
    (* the time the request named *)
    | AnswerTime
    (* the contents, told as this form *)
    | AnswerUtf8
    | AnswerLatin
    | AnswerPng
    (* the contents have no such form *)
    | AnswerRefused

fun x11_answer_of(atoms: &FormAtoms, contents: SelectionContents, target: ulint):<> SelectionAnswer

(* The answer to TARGETS: the forms of the contents, the first n of the list. *)
stadef FORMS_MAX = 8

macdef FORMS_MAX = 8

fun x11_forms_of(
    atoms: &FormAtoms,
    contents: SelectionContents,
    list: &(@[ulint][FORMS_MAX]) >> _
):<!wrt> [n:pos | n <= FORMS_MAX] int(n)

(* i items of f bits hold at least n bytes. Items of 32 bits stand in C longs, which are no smaller. *)
stadef PROPERTY_HOLDS(f:int,i:int,n:int) =
    n == 0 || (f == 8 && n <= i) || (f == 16 && n <= 2 * i) || (f == 32 && n <= 4 * i)

(* How many bytes of a property are taken: all of them, or as many as there is room for; none of a format
   X does not have. *)
fun x11_property_bytes{f:int}{i,c:nat | c <= SZ_MAX}(
    format: int(f),
    items: size_t(i),
    room: int(c)
):<> [n:nat | n <= c; PROPERTY_HOLDS(f,i,n)] int(n)
