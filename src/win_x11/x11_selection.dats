#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "foundation/arith.sats"
staload "win_x11/x11_selection.sats"

(* The eight bytes every PNG file starts with. *)
implement x11_contents_of(data) =
    if buf_has_str_at(data, 0, "\211PNG\r\n\032\n") then
        ContentsPng()
    else
        ContentsText()

(* Whether the target is one of the forms a text is told as UTF8_STRING in. *)
fn is_utf8_form(atoms: &FormAtoms, target: ulint):<> bool =
    target = atoms.utf8
        orelse target = atoms.text
        orelse target = atoms.plain
        orelse target = atoms.plain_lower
        orelse target = atoms.plain_upper

fn text_answer(atoms: &FormAtoms, target: ulint):<> SelectionAnswer =
    if is_utf8_form(atoms, target) then
        AnswerUtf8()
    else if target = atoms.latin then
        AnswerLatin()
    else
        AnswerRefused()

implement x11_answer_of(atoms, contents, target) =
    if target = atoms.targets then
        AnswerForms()
    else if target = atoms.timestamp then
        AnswerTime()
    else
        case+ contents of
        | ContentsText() => text_answer(atoms, target)
        | ContentsPng() =>
            if target = atoms.png then
                AnswerPng()
            else
                AnswerRefused()

implement x11_forms_of(atoms, contents, list) = let
    val () = list.[0] := atoms.targets
    val () = list.[1] := atoms.timestamp
in
    case+ contents of
    | ContentsPng() => let
            val () = list.[2] := atoms.png
        in
            3
        end
    | ContentsText() => let
            val () = list.[2] := atoms.utf8
            val () = list.[3] := atoms.latin
            val () = list.[4] := atoms.text
            val () = list.[5] := atoms.plain
            val () = list.[6] := atoms.plain_lower
            val () = list.[7] := atoms.plain_upper
        in
            8
        end
end

(* The items that can matter: no byte past the room is taken. *)
fn items_within{i,c:nat}(
    items: size_t(i),
    room: int(c)
):<> [k:nat | k <= i; k <= c; k == i || k == c] int(k) =
    if items <= i2sz(room) then sz2i(items) else room

implement x11_property_bytes(format, items, room) = let
    val k = items_within(items, room)
in
    if format = 8 then
        k
    else if format = 16 then
        if k <= room / 2 then 2 * k else room
    else if format = 32 then
        if k <= room / 4 then 4 * k else room
    else
        0
end
