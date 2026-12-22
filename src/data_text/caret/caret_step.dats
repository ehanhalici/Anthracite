#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "data_text/caret/caret_step.sats"

(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

macdef LINE_FEED = 10

implement text_span(caret, mark) =
    if caret < mark then
        @{start = caret, finish = mark}
    else
        @{start = mark, finish = caret}

fn class_code(c: CharClass):<> natLt(3) =
    case+ c of
    | ClassBlank() => 0
    | ClassWord() => 1
    | ClassOther() => 2

implement is_class(a, b) = class_code(a) = class_code(b)

implement byte_class(b) =
    if b <= 32 then
        ClassBlank()
    else if (b >= 97 andalso b <= 122)
        orelse (b >= 65 andalso b <= 90)
        orelse (b >= 48 andalso b <= 57)
        orelse (b >= 128)
    then
        ClassWord()
    else
        ClassOther()

(* The walks move a position i <= t by character boundaries: back toward 0 (i is the measure) or
   forward toward t (t - i is the measure). *)
fun class_back{src:vtype}{t,i:nat | i <= t; t <= SZ_MAX} .<i>. (
    s: !src,
    read: TextReader(src, t),
    i: int(i),
    cls: CharClass
):<1> [r:nat | r <= i] int(r) =
    if i <= 0 then
        i
    else if is_class(byte_class(read.byte(s, i - 1)), cls) then
        class_back(s, read, read.back(s, i), cls)
    else
        i

fn word_left{src:vtype}{t,c:nat | c <= t; t <= SZ_MAX}(
    s: !src,
    read: TextReader(src, t),
    c: int(c)
):<1> [r:nat | r <= c] int(r) = let
    val i = class_back(s, read, c, ClassBlank)
in
    if i > 0 then
        class_back(s, read, i, byte_class(read.byte(s, i - 1)))
    else
        i
end

fun class_on{src:vtype}{t,i:nat | i <= t; t <= SZ_MAX} .<t-i>. (
    s: !src,
    read: TextReader(src, t),
    i: int(i),
    cls: CharClass
):<1> [r:nat | i <= r; r <= t] int(r) =
    if i >= read.length then
        i
    else if is_class(byte_class(read.byte(s, i)), cls) then
        class_on(s, read, read.next(s, read.length, i), cls)
    else
        i

(* The blanks from i on, stopping at a line feed. *)
fun blank_on{src:vtype}{t,i:nat | i <= t; t <= SZ_MAX} .<t-i>. (
    s: !src,
    read: TextReader(src, t),
    i: int(i)
):<1> [r:nat | i <= r; r <= t] int(r) =
    if i >= read.length then
        i
    else let
        val b = read.byte(s, i)
    in
        if is_class(byte_class(b), ClassBlank) andalso b <> LINE_FEED then
            blank_on(s, read, read.next(s, read.length, i))
        else
            i
    end

fn word_right{src:vtype}{t,c:nat | c <= t; t <= SZ_MAX}(
    s: !src,
    read: TextReader(src, t),
    c: int(c)
):<1> [r:nat | c <= r; r <= t] int(r) =
    if c >= read.length then
        c
    else let
        val cls = byte_class(read.byte(s, c))
        val after = class_on(s, read, c, cls)
    in
        if is_class(cls, ClassBlank) then
            after
        else
            blank_on(s, read, after)
    end

fn step_from{src:vtype}{t,c:nat | c <= t; t <= SZ_MAX}(
    s: !src,
    read: TextReader(src, t),
    step: CaretStep,
    c: int(c)
):<1> [p:nat | p <= t] int(p) =
    case+ step of
    | StepLeft() => read.back(s, c)
    | StepRight() => read.next(s, read.length, c)
    | StepWordLeft() => word_left(s, read, c)
    | StepWordRight() => word_right(s, read, c)
    | StepTextStart() => 0
    | StepTextEnd() => read.length

(* A step that keeps nothing selected: Left and Right end a selection at that end of it. *)
fn step_move{src:vtype}{t,c,m:nat | c <= t; m <= t; t <= SZ_MAX}(
    s: !src,
    read: TextReader(src, t),
    step: CaretStep,
    caret: int(c),
    mark: int(m)
):<1> [p:nat | p <= t] int(p) = let
    val span = text_span(caret, mark)
in
    if span.start = span.finish then
        step_from(s, read, step, caret)
    else
        case+ step of
        | StepLeft() => span.start
        | StepRight() => span.finish
        | StepWordLeft() => word_left(s, read, caret)
        | StepWordRight() => word_right(s, read, caret)
        | StepTextStart() => 0
        | StepTextEnd() => read.length
end

fn is_arabic_lead(b: TextByte):<> bool = b >= 216 andalso b <= 219

(* Whether the character at c, or one of the two bytes before it, is an Arabic letter. *)
fn beside_arabic{src:vtype}{t,c:nat | c <= t; t <= SZ_MAX}(
    s: !src,
    read: TextReader(src, t),
    c: int(c)
):<1> bool =
    if (
        if c < read.length then
            is_arabic_lead(read.byte(s, c))
        else
            false
    )
    then
        true
    else if (
        if c > 0 then
            is_arabic_lead(read.byte(s, c - 1))
        else
            false
    )
    then
        true
    else if c > 1 then
        is_arabic_lead(read.byte(s, c - 2))
    else
        false

implement step_on_screen(s, read, step, caret) =
    case+ step of
    | StepLeft() =>
        if beside_arabic(s, read, caret) then
            StepRight()
        else
            StepLeft()
    | StepRight() =>
        if beside_arabic(s, read, caret) then
            StepLeft()
        else
            StepRight()
    | StepWordLeft() => step
    | StepWordRight() => step
    | StepTextStart() => step
    | StepTextEnd() => step

implement move_by(step) = @{step = step, reach = CaretMoves()}

implement select_by(step) = @{step = step, reach = CaretSelects()}

implement caret_target(s, read, motion, caret, mark) =
    case+ motion.reach of
    | CaretSelects() => step_from(s, read, motion.step, caret)
    | CaretMoves() => step_move(s, read, motion.step, caret, mark)

implement caret_cut(s, read, step, caret, mark) = let
    val span = text_span(caret, mark)
in
    if span.start < span.finish then
        span
    else let
        val to = step_from(s, read, step, caret)
    in
        text_span(caret, to)
    end
end
