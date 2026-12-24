(* The wrapped query (query_box.sats) on the vendored faces at 16 px, without a display: where its
   rows break, and where Up / Down take the caret. The latin face is monospaced, so a column of
   the text stays a column of pixels.
   Arguments: generated asset directory, Unicode source directory, primary, fallback, symbol and
   emoji face. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "foundation/pixel.sats"
staload "mem.sats"
staload "airlock.sats"
staload "os/cstr.sats"
staload "os/process.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/font_text_types.sats"
#include "support/test_font_files.hats"
staload "data_ast/layout/visual_rows.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/commands/ui_menu.sats"
staload "ui_workspace/visual/visual_navigation.sats"
staload "ui_workspace/search/query_box.sats"
staload "support/test_os_airlock.sats"

#define FONT_PIXELS 16
(* The box's margins take 50 of these: 150 pixels of text, 15 characters. *)
#define PANEL 200

fun expect(name: string, ok: bool): int =
    if ok then
        0
    else let
        val () = println!("case ", name, " failed")
    in
        1
    end

fun text_of(text: string): Buf = let
    var b = buf_make(64)
    val () = buffer_append_string(b, text)
in
    b
end

fun row_is(rows: !VisualRows, i: Nat, start: int, finish: int): bool = let
    val @(ok, row) = visual_rows_at(rows, i)
    val () = println!("row ", i, " ", row.start, "..", row.finish, " width=", row.width)
in
    ok andalso ieq(row.start, start) andalso ieq(row.finish, finish)
end

(* A row ends after the blank that follows its last word. *)
fun case_words(f: !Font): int = let
    val b = text_of("alpha beta gamma delta epsilon")
    val rows = query_rows(f, b, PANEL)
    val ok =
        ieq(query_row_count(rows), 3)
            andalso row_is(rows, 0, 0, 11)
            andalso row_is(rows, 1, 11, 23)
            andalso row_is(rows, 2, 23, 30)
    val () = visual_rows_dispose(rows)
    val () = buf_free(b)
in
    expect("words", ok)
end

(* A word wider than the box breaks between characters; an empty query has no rows; a short one
   has one. *)
fun case_counts(f: !Font): int = let
    val long = text_of("abcdefghijklmnopqrstuvwxyzabcdefghijklmn")
    val empty = text_of("")
    val short = text_of("layout")
    val a = query_rows(f, long, PANEL)
    val b = query_rows(f, empty, PANEL)
    val c = query_rows(f, short, PANEL)
    val ok =
        row_is(a, 0, 0, 15)
            andalso row_is(a, 1, 15, 30)
            andalso row_is(a, 2, 30, 40)
            andalso ieq(query_row_count(a), 3)
            andalso ieq(query_row_count(b), 0)
            andalso ieq(query_row_count(c), 1)
    val () = visual_rows_dispose(a)
    val () = visual_rows_dispose(b)
    val () = visual_rows_dispose(c)
    val () = buf_free(long)
    val () = buf_free(empty)
    val () = buf_free(short)
in
    expect("counts", ok)
end

(* One Up / Down from the selection (caret, mark) to the expected one. *)
fun goes(
    f: !Font,
    text: string,
    from: LineSelection,
    edit: VerticalEdit,
    caret: int,
    mark: int
): bool = let
    val b = text_of(text)
    var sel: LineSelection = from
    var scratch = buf_make(64)
    val () = query_vertical(f, b, sel, PANEL, edit, scratch)
    val () = println!("to caret=", sel.caret, " mark=", sel.mark)
    val ok = ieq(sel.caret, caret) andalso ieq(sel.mark, mark)
    val () = buf_free(scratch)
    val () = buf_free(b)
in
    ok
end

macdef TEXT = "alpha beta gamma delta epsilon"

fun case_vertical(f: !Font): int = let
    val down = goes(f, TEXT, @{caret = 2, mark = 2}, MoveDown, 13, 13)
    val up = goes(f, TEXT, @{caret = 13, mark = 13}, MoveUp, 2, 2)
    val up_again = goes(f, TEXT, @{caret = 25, mark = 25}, MoveUp, 13, 13)
    val select = goes(f, TEXT, @{caret = 2, mark = 2}, SelectDown, 13, 2)
    val drops = goes(f, TEXT, @{caret = 13, mark = 4}, MoveDown, 25, 25)
in
    expect("vertical", down andalso up andalso up_again andalso select andalso drops)
end

(* The first and the last row keep the caret; a shorter row takes it to its end, and a wrapped
   row's end stays in that row. *)
fun case_edges(f: !Font): int = let
    val first = goes(f, TEXT, @{caret = 2, mark = 0}, MoveUp, 2, 2)
    val last = goes(f, TEXT, @{caret = 25, mark = 25}, MoveDown, 25, 25)
    val shorter = goes(f, TEXT, @{caret = 21, mark = 21}, MoveDown, 30, 30)
    val stays = goes(f, "ab abcdefghijklmno x", @{caret = 17, mark = 17}, MoveUp, 2, 2)
    val empty = goes(f, "", @{caret = 0, mark = 0}, MoveDown, 0, 0)
in
    expect("edges", first andalso last andalso shorter andalso stays andalso empty)
end

fun enabled(f: !Font): bool = let
    val location: NativeAssetLocation = @{generated = argument_at(1), source = argument_at(2)}
in
    case+ font_text_enable(f, location) of
    | ~FontTextEnabled() => true
    | ~FontTextAlreadyEnabled() => true
    | ~FontTextAssetsFailed(e) => false
end

implement main0() =
    if ine(argument_count(), 7) then
        exit(2)
    else let
        val f = font_open()
        val primary = font_use_file(f, argument_at(3))
        val fallback = font_use_fallback_file(f, argument_at(4))
        val symbol = font_use_symbol_file(f, argument_at(5))
        val emoji = font_use_emoji_file(f, argument_at(6))
        val () = font_set_px(f, FONT_PIXELS)
        val ok = primary andalso fallback andalso symbol andalso emoji andalso enabled(f)
        val errors = (
            if ok then
                case_words(f) + case_counts(f) + case_vertical(f) + case_edges(f)
            else
                1
        ): int
        val () = font_free(f)
        val () = println!("event=query_box_contracts cases=4 errors=", errors)
    in
        if igt(errors, 0) then exit(1) else ()
    end
