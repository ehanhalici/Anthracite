(* The selection as X11 programs ask for it (win_x11/x11_selection.sats):
   - what the contents are taken for: a PNG image only with all eight bytes of its signature;
   - the answer to every form, and to atoms that are none, for a text, an empty text and an image;
   - the list of the forms: each form in it is answered, no other is, and none is there twice;
   - the bytes taken of a property of 8, 16 and 32 bits an item against the same sum in 64 bits, around
     every edge of the room, and of formats X does not have. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "win_x11/x11_selection.sats"

(* The atoms 101 .. 109, in the order of the record. *)
fn atoms_here(): FormAtoms =
    @{
        targets = 101UL,
        timestamp = 102UL,
        utf8 = 103UL,
        latin = 104UL,
        text = 105UL,
        plain = 106UL,
        plain_lower = 107UL,
        plain_upper = 108UL,
        png = 109UL
    }

(* ---- Contents ---- *)

fn bytes_of(s: string): Buf = let
    var b = buf_make(64)
    val () = buf_push_cstr(b, s)
in
    b
end

fn contents_name(contents: SelectionContents): string =
    case+ contents of
    | ContentsText() => "text"
    | ContentsPng() => "png"

fn contents_wrong(s: string, expected: string): Nat = let
    val b = bytes_of(s)
    val told = contents_name(x11_contents_of(b))
    val () = buf_free(b)
in
    test_miss(told = expected)
end

fn all_contents_wrong(): Nat =
    contents_wrong("", "text")
        + contents_wrong("not", "text")
        + contents_wrong("PNG\r\n\032\n", "text")
        + contents_wrong("\211PNG\r\n\032", "text")
        + contents_wrong("\211PNG\r\n\032x", "text")
        + contents_wrong(" \211PNG\r\n\032\n", "text")
        + contents_wrong("\211PNG\r\n\032\n", "png")
        + contents_wrong("\211PNG\r\n\032\nIHDR", "png")
        + contents_wrong("\377\330\377\340", "text")

(* ---- Answers ---- *)

fn answer_name(answer: SelectionAnswer): string =
    case+ answer of
    | AnswerForms() => "forms"
    | AnswerTime() => "time"
    | AnswerUtf8() => "utf8"
    | AnswerLatin() => "latin"
    | AnswerPng() => "png"
    | AnswerRefused() => "refused"

fn answer_wrong(target: ulint, text: string, image: string): Nat = let
    var atoms: FormAtoms = atoms_here()
in
    test_miss(answer_name(x11_answer_of(atoms, ContentsText(), target)) = text)
        + test_miss(answer_name(x11_answer_of(atoms, ContentsPng(), target)) = image)
end

fn answers_wrong(): Nat =
    answer_wrong(101UL, "forms", "forms")
        + answer_wrong(102UL, "time", "time")
        + answer_wrong(103UL, "utf8", "refused")
        + answer_wrong(104UL, "latin", "refused")
        + answer_wrong(105UL, "utf8", "refused")
        + answer_wrong(106UL, "utf8", "refused")
        + answer_wrong(107UL, "utf8", "refused")
        + answer_wrong(108UL, "utf8", "refused")
        + answer_wrong(109UL, "refused", "png")
        + answer_wrong(0UL, "refused", "refused")
        + answer_wrong(1UL, "refused", "refused")
        + answer_wrong(110UL, "refused", "refused")
        + answer_wrong(0x100000067UL, "refused", "refused")

(* ---- The list of the forms ---- *)

fun times_listed{n,i:nat | i <= n; n <= FORMS_MAX} .<n-i>. (
    list: &(@[ulint][FORMS_MAX]),
    n: int(n),
    i: int(i),
    form: ulint,
    times: Nat
): Nat =
    if i < n then
        times_listed(list, n, i + 1, form, (if list.[i] = form then times + 1 else times))
    else
        times

fn is_answered(answer: SelectionAnswer): bool =
    case+ answer of
    | AnswerRefused() => false
    | AnswerForms() => true
    | AnswerTime() => true
    | AnswerUtf8() => true
    | AnswerLatin() => true
    | AnswerPng() => true

(* Every atom from 90 to 119: listed once when it is answered, else not at all. *)
fun forms_wrong_from{a:nat | a <= 120} .<120-a>. (
    contents: SelectionContents,
    a: int(a),
    wrong: Nat
): Nat =
    if a < 120 then let
        var atoms: FormAtoms = atoms_here()
        var list = @[ulint][FORMS_MAX] (0UL)
        val n = x11_forms_of(atoms, contents, list)
        val form = g0int2uint_int_ulint(a)
        val expected = (
            if is_answered(x11_answer_of(atoms, contents, form)) then
                1
            else
                0
        ): Nat
        val ok = times_listed(list, n, 0, form, 0) = expected
    in
        forms_wrong_from(contents, a + 1, wrong + test_miss(ok))
    end else
        wrong

(* The order programs have been told the forms in; TARGETS is the first. *)
fn order_wrong(): Nat = let
    var atoms: FormAtoms = atoms_here()
    var text = @[ulint][FORMS_MAX] (0UL)
    val n = x11_forms_of(atoms, ContentsText(), text)
    var image = @[ulint][FORMS_MAX] (0UL)
    val k = x11_forms_of(atoms, ContentsPng(), image)
in
    test_miss(n = 8)
        + test_miss(text.[0] = 101UL)
        + test_miss(text.[1] = 102UL)
        + test_miss(text.[2] = 103UL)
        + test_miss(text.[3] = 104UL)
        + test_miss(text.[7] = 108UL)
        + test_miss(k = 3)
        + test_miss(image.[0] = 101UL)
        + test_miss(image.[1] = 102UL)
        + test_miss(image.[2] = 109UL)
end

(* ---- Properties ---- *)

(* The bytes of i items of the format, as many as there is room for. *)
fn bytes_expected(format: int, i: int, room: int): llint = let
    val whole = g0int2int_int_llint(i) * g0int2int_int_llint(format / 8)
    val most = g0int2int_int_llint(room)
in
    if whole < most then whole else most
end

fn bytes_wrong{f:int}{i,c:nat | c <= SZ_MAX}(format: int(f), i: int(i), room: int(c)): Nat = let
    val n = x11_property_bytes(format, i2sz(i), room)
in
    test_miss(g0int2int_int_llint(n) = bytes_expected(format, i, room))
end

fn formats_wrong{i,c:nat | c <= SZ_MAX}(i: int(i), room: int(c)): Nat =
    bytes_wrong(0, i, room)
        + bytes_wrong(8, i, room)
        + bytes_wrong(16, i, room)
        + bytes_wrong(32, i, room)

fun items_wrong{i,c:nat | i <= 40; c <= SZ_MAX} .<40-i>. (
    i: int(i),
    room: int(c),
    wrong: Nat
): Nat =
    if i < 40 then
        items_wrong(i + 1, room, wrong + formats_wrong(i, room))
    else
        wrong

fun rooms_wrong{c:nat | c <= 40} .<40-c>. (room: int(c), wrong: Nat): Nat =
    if room < 40 then
        rooms_wrong(room + 1, wrong + items_wrong(0, room, 0))
    else
        wrong

(* The room of a paste (INGRESS_PASTE_MAX_BYTES), the greatest buffer, and more items than an int holds:
   the product of none of them is formed in an int. *)
fn far_wrong(): Nat =
    formats_wrong(4194304, 4194305)
        + formats_wrong(1048576, 4194305)
        + formats_wrong(4194305, 4194305)
        + formats_wrong(2147483647, 4194305)
        + formats_wrong(2147483647, 1073741823)
        + formats_wrong(536870911, 1073741823)
        + formats_wrong(268435456, 1073741823)
        + test_miss(x11_property_bytes(8, g1int2uint_int_size(2147483647) * i2sz(4), 100) = 100)
        + test_miss(x11_property_bytes(32, g1int2uint_int_size(2147483647) * i2sz(4), 101) = 101)
        + test_miss(x11_property_bytes(24, i2sz(9), 100) = 0)
        + test_miss(x11_property_bytes(64, i2sz(9), 100) = 0)
        + test_miss(x11_property_bytes(~8, i2sz(9), 100) = 0)

implement main() = let
    val contents = all_contents_wrong()
    val answers = answers_wrong()
    val forms =
        forms_wrong_from(ContentsText(), 90, 0)
            + forms_wrong_from(ContentsPng(), 90, 0)
            + order_wrong()
    val bytes = rooms_wrong(0, 0) + far_wrong()
    val live = mem_live()
    val () = println!(
        "event=x11_selection_contract contents=",
        contents,
        " answers=",
        answers,
        " forms=",
        forms,
        " bytes=",
        bytes,
        " live=",
        live
    )
in
    if contents + answers + forms + bytes + live = 0 then
        0
    else
        1
end
