(* What a keyboard outside the program sees and changes (win/text_field.sats): its edits against a text kept by hand, the
   ones that are none, and the window against its rules at every place of a text. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "effect/need.sats"
staload "win/text_field.sats"

(* One failed check, named. *)
fn check(what: string, ok: bool): [x:nat | x <= 1] int(x) = let
    val () =
        if ok then
            ()
        else
            println!("event=check status=failed what=", what)
in
    test_miss(ok)
end

(* ---- Edits ---- *)

fn answer_number(answer: EditAnswer): int =
    case+ answer of
    | EditTaken() => 0
    | EditStale() => 1
    | EditNonsense() => 2

(* held was shown as the first showing; the edit answers so, and leaves this text. *)
fn edit_gives(held: string, edit: FieldEdit, typed: string, answer: int, left: string): bool = let
    var field: TextField = text_field_none()
    val () = field_shown(field, FieldNote(), field_place_none(), need_path(held))
    val text = buf_index_open(need_path(typed))
    val given = answer_number(field_edited(field, edit, text))
    val () = bufn_free(text)
    val () = buf_terminate(field.text)
    val same = cstr_same(buf_cstr(field.text), left)
    val () = text_field_free(field)
in
    given = answer andalso same
end

fn edit(turn: Nat, start: Sz, finish: Sz, caret: Sz): FieldEdit =
    @{turn = turn, start = start, finish = finish, anchor = caret, caret = caret}

(* "şu" is three bytes, the first two one character. *)
fn edits_wrong(): Nat =
    check("typed in the middle", edit_gives("abc", edit(1, 1, 1, 2), "x", 0, "axbc"))
        + check("typed at the end", edit_gives("abc", edit(1, 3, 3, 4), "x", 0, "abcx"))
        + check("a word corrected", edit_gives("teh cat", edit(1, 0, 3, 3), "the", 0, "the cat"))
        + check("taken away", edit_gives("abc", edit(1, 1, 3, 1), "", 0, "a"))
        + check("only the caret", edit_gives("abc", edit(1, 2, 2, 0), "", 0, "abc"))
        + check(
            "behind a character of two bytes",
            edit_gives("\305\237u", edit(1, 2, 3, 2), "", 0, "\305\237")
        )
        + check("inside a character", edit_gives("\305\237u", edit(1, 1, 3, 1), "", 2, "\305\237u"))
        + check("the caret inside one", edit_gives("a", edit(1, 1, 1, 2), "\305\237", 2, "a"))
        + check("the caret past the end", edit_gives("a", edit(1, 1, 1, 3), "b", 2, "a"))
        + check("backwards", edit_gives("abc", edit(1, 2, 1, 1), "", 2, "abc"))
        + check("past the end", edit_gives("abc", edit(1, 1, 4, 1), "", 2, "abc"))
        + check("of an older showing", edit_gives("abc", edit(0, 1, 1, 2), "x", 1, "abc"))
        + check("of one to come", edit_gives("abc", edit(2, 1, 1, 2), "x", 1, "abc"))

(* ---- What is shown already ---- *)

fn shows(kind: FieldKind, at: Sz, caret: Sz, text: string): bool = let
    var field: TextField = text_field_none()
    val shown = @{at = 5, anchor = 1, caret = 1}: FieldPlace
    val () = field_shown(field, FieldNote(), shown, need_path("abc"))
    val b = buf_index_open(need_path(text))
    val same = field_is_shown(field, kind, @{at = at, anchor = 1, caret = caret}, b)
    val () = bufn_free(b)
    val () = text_field_free(field)
in
    same
end

fn shown_wrong(): Nat =
    check("the same", shows(FieldNote(), 5, 1, "abc"))
        + check("another field", not(shows(FieldLine(), 5, 1, "abc")))
        + check("elsewhere in the text", not(shows(FieldNote(), 6, 1, "abc")))
        + check("another caret", not(shows(FieldNote(), 5, 2, "abc")))
        + check("another text", not(shows(FieldNote(), 5, 1, "abd")))
        + check("a longer one", not(shows(FieldNote(), 5, 1, "abcd")))

(* ---- The window ---- *)

#define LENGTH 20000
#define STEP 7

(* The caret walks through the text to its end, and the window goes along: how many windows there were. A window that holds
   less than 256 bytes on a side where there is more text, or more than there is room for, is wrong. *)
fun walk{c:nat | c <= LENGTH} .<LENGTH-c>. (
    c: int(c),
    at: Nat,
    len: Nat,
    windows: Nat,
    wrong: Nat
): @(Nat, Nat) = let
    val w = field_window(LENGTH, c, c, at, len)
    val start_well = w.start = 0 orelse c - w.start >= 256
    val end_well = w.finish = LENGTH orelse w.finish - c >= 256
    val fits = w.finish - w.start <= FIELD_ROOM
    val wrong = (
        if start_well andalso end_well andalso fits then
            wrong
        else
            wrong + 1
    ): Nat
    val same = w.start = at andalso w.finish - w.start = len
    val windows = (if same then windows else windows + 1): Nat
in
    if c + STEP > LENGTH then
        @(windows, wrong)
    else
        walk(c + STEP, w.start, w.finish - w.start, windows, wrong)
end

fn windows_wrong(): Nat = let
    val @(windows, wrong) = walk(0, 0, 0, 0, 0)
    val () = println!("event=text_field_walk windows=", windows)
    val whole = field_window(100, 40, 60, 0, 0)
    val long = field_window(LENGTH, 9000, 9000, 0, 15000)
in
    check("every window along the walk", wrong = 0)
        + check("few of them", windows > 1 andalso windows < 20)
        + check("a short text is shown whole", whole.start = 0 andalso whole.finish = 100)
        + check("a window that grew too long", long.finish - long.start <= FIELD_ROOM)
end

implement main() = let
    val wrong = edits_wrong() + shown_wrong() + windows_wrong()
    val live = mem_live()
    val () = println!("event=text_field_contracts wrong=", wrong, " live=", live)
in
    if wrong > 0 then 1 else if live = 0 then 0 else 1
end
