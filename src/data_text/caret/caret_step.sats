staload "foundation/arith.sats"

(* Where a key takes the caret of any edited text: the note (DocOf) and the one-line boxes (Buf)
   share these rules and only differ in how their bytes are read. Positions are byte offsets on
   UTF-8 character starts. *)

(* One step of the caret. A word step to the left passes the blanks before the caret, then the
   run of one class before them; one to the right passes the run the caret stands in, then the
   blanks after it up to a line feed (from a blank: only the blanks). *)
datatype CaretStep =
    | StepLeft
    | StepRight
    | StepWordLeft
    | StepWordRight
    | StepTextStart
    | StepTextEnd

(* Whether the other end of the selection comes along (nothing stays selected) or stays. *)
datatype CaretReach =
    | CaretMoves
    | CaretSelects

typedef CaretMotion = @{
    step = CaretStep,
    reach = CaretReach
}

fun move_by(step: CaretStep):<> CaretMotion
fun select_by(step: CaretStep):<> CaretMotion

(* A byte of a text as its reader gives it: ~1 past the bytes a Buf holds (buf_peek). *)
typedef TextByte = [v:int | ~1 <= v; v < 256] int(v)

(* How a text of t bytes is read: the byte at a position, and the character boundary before and
   after one (the start / the end of the text stays); next is given the length, which a Buf does
   not carry in its type. *)
typedef TextReader(src:vtype,t:int) = @{
    length = int(t),
    byte = {p:nat | p < t}(!src, int(p)) -<fun1> TextByte,
    back = {p:nat | p <= t}(!src, int(p)) -<fun1> [r:nat | r <= p; r == 0 || r < p] int(r),
    next = {p:nat | p <= t}(!src, int(t), int(p)) -<fun1> [r:nat |
        p <= r;
        r <= t;
        p == t || p < r
    ] int(r)
}

(* The bytes between two positions, in order: the selection between a caret and its mark. *)
typedef TextSpan(t:int) = [a,b:nat | a <= b; b <= t] @{
    start = int(a),
    finish = int(b)
}

fn text_span{c,m:nat}(caret: int(c), mark: int(m)):<> [a,b:nat |
    a <= b;
    (a == c && b == m) || (a == m && b == c)
] @{start = int(a), finish = int(b)}

(* Left and Right go the way they point on the screen: beside Arabic the text runs the other way,
   so the two change places. For a text whose caret is drawn at its glyph. *)
fun step_on_screen{src:vtype}{t,c:nat | c <= t; t <= SZ_MAX}(
    s: !src,
    read: TextReader(src, t),
    step: CaretStep,
    caret: int(c)
):<1> CaretStep

(* The caret after the step: to the left / right without Select, a selection ends at its start /
   end instead. *)
fn caret_target{src:vtype}{t,c,m:nat | c <= t; m <= t; t <= SZ_MAX}(
    s: !src,
    read: TextReader(src, t),
    motion: CaretMotion,
    caret: int(c),
    mark: int(m)
):<1> [p:nat | p <= t] int(p)

(* What a delete key removes: the selection, else the bytes between the caret and where the step
   takes it. *)
fun caret_cut{src:vtype}{t,c,m:nat | c <= t; m <= t; t <= SZ_MAX}(
    s: !src,
    read: TextReader(src, t),
    step: CaretStep,
    caret: int(c),
    mark: int(m)
):<1> TextSpan(t)

(* The class of a byte, by which words are told apart: a blank is a byte up to the space; a word
   byte is an ASCII letter or digit or any byte of a multi-byte character. *)
datatype CharClass =
      ClassBlank
    | ClassWord
    | ClassOther

fun byte_class(b: TextByte):<> CharClass
fun is_class(a: CharClass, b: CharClass):<> bool
