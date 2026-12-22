(* The one-line editor shared by the file tree's rename field, the new file / folder prompt,
   the vault path field and the search query (ui_menu.sats edit_line): Ctrl+A / C / X / V,
   a selection replaced or removed by typing, Backspace and Delete, a paste that keeps the line
   one line, the caret moved by Left / Right / Home / End over UTF-8 characters, editing at the
   caret and a partial selection made with Shift, the word steps of Ctrl and the keymap. Each case starts from its own text with the
   caret at its end (a field that just took the keys); a failed case prints its name. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "mem.sats"
staload "os/cstr.sats"
staload "core_platform/input.sats"
staload "data_text/source/text_source.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/commands/ui_keymap.sats"
staload "ui_workspace/commands/ui_menu.sats"
#include "support/test_text_scan.hats"

macdef CHAR_LOWER_Y = 121

fun no_mods(): Mods = @{ctrl = false, shift = false, alt = false}

fun ctrl_mods(): Mods = @{ctrl = true, shift = false, alt = false}

fun shift_mods(): Mods = @{ctrl = false, shift = true, alt = false}

(* Ctrl with a letter. *)
fun chord(c: KeyChar): KeyPress = KeyPressOf(c, Some_vt(c), ctrl_mods())

(* A letter without a modifier: what it types comes as the text of the press. *)
fun letter(c: KeyChar): KeyPress = KeyPressOf(c, Some_vt(c), no_mods())

fun named(k: Key): KeyPress = KeyPressOf(key_code(k), None_vt(), no_mods())

(* A named key with Ctrl, and with Ctrl and Shift. *)
fun ctrl_key(k: Key): KeyPress = KeyPressOf(key_code(k), None_vt(), ctrl_mods())

fun ctrl_shift_key(k: Key): KeyPress =
    KeyPressOf(key_code(k), None_vt(), @{ctrl = true, shift = true, alt = false})

(* A named key with Shift held. *)
fun shifted(k: Key): KeyPress = KeyPressOf(key_code(k), None_vt(), shift_mods())

(* Shift alone: a key that names nothing and types nothing. *)
fun shift_alone(): KeyPress = KeyPressOf(0, None_vt(), shift_mods())

fun line_with(s: string): Buf = let
    var b = buf_make(16)
    val () = buffer_append_string(b, s)
in
    b
end

fun bytes_of(s: string): [n:nat] BufN(n) = buf_index_open(line_with(s))

fun is_text(b: !Buf, s: string): bool =
    case+ strlen_of(s) of
    | ~StrlenFits(n) => ieq(buf_len(b), n) andalso (ieq(n, 0) orelse test_text_token_is(b, 0, n, s))
    | ~StrlenTooLong() => false

(* One key press on the line under the keymap km; typed is what the key typed. *)
fun press_under(
    line: &Buf >> Buf,
    sel: &LineSelection >> _,
    clip: &Buf >> Buf,
    km: !Keymap,
    k: KeyPress,
    typed: string
): EditResult = let
    val text = bytes_of(typed)
    val r = edit_line(line, sel, clip, km, ArrowsByText, k, text)
    val () = bufn_free(text)
    val () = key_press_free(k)
in
    r
end

(* The same under the default keymap. *)
fun press(
    line: &Buf >> Buf,
    sel: &LineSelection >> _,
    clip: &Buf >> Buf,
    k: KeyPress,
    typed: string
): EditResult = let
    var km: Keymap = keymap_empty()
    val () = keymap_load_defaults(km)
    val r = press_under(line, sel, clip, km, k, typed)
    val () = keymap_free(km)
in
    r
end

fun paste(line: &Buf >> Buf, sel: &LineSelection >> _, pasted: string): EditResult = let
    val bytes = bytes_of(pasted)
    val r = edit_line_paste(line, sel, bytes)
    val () = bufn_free(bytes)
in
    r
end

(* The whole text is selected (Ctrl+A): the caret at the end, the mark at the start. *)
fun all_selected(line: !Buf, sel: LineSelection): bool = let
    val n = buf_len(line)
    val c = edit_line_caret(line, sel)
    val m = edit_line_mark(line, sel)
in
    igt(n, 0) andalso ieq(c, n) andalso ieq(m, 0)
end

fun nothing_selected(line: !Buf, sel: LineSelection): bool = let
    val c = edit_line_caret(line, sel)
    val m = edit_line_mark(line, sel)
in
    ieq(c, m)
end

(* The caret is at byte c and the mark at byte m. *)
fun selection_is(line: !Buf, sel: LineSelection, c: int, m: int): bool = let
    val at_c = edit_line_caret(line, sel)
    val at_m = edit_line_mark(line, sel)
in
    ieq(at_c, c) andalso ieq(at_m, m)
end

(* The caret is at byte c and nothing is selected. *)
fun caret_is(line: !Buf, sel: LineSelection, c: int): bool = selection_is(line, sel, c, c)

(* The text is t and the caret at byte c with nothing selected. *)
fun line_is(line: !Buf, sel: LineSelection, t: string, c: int): bool = let
    val same = is_text(line, t)
    val at = caret_is(line, sel, c)
in
    same andalso at
end

fun expect(name: string, ok: bool): int =
    if ok then
        0
    else let
        val () = println!("event=line_edit case=", name, " status=failed")
    in
        1
    end

(* The whole name selected: nothing changes but the drawn selection, which starts at 0. *)
fun case_select_all(): int = let
    var line = line_with("eski_not")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val caret_mark = edit_line_mark(line, sel)
    val r = press(line, sel, clip, chord(CHAR_LOWER_A), "")
    val all_mark = edit_line_mark(line, sel)
    val same = is_text(line, "eski_not")
    val nothing_copied = ieq(buf_len(clip), 0)
    val whole_selected = all_selected(line, sel)
    val ok =
        is_edit_none(r)
            andalso whole_selected
            andalso ieq(caret_mark, 8)
            andalso ieq(all_mark, 0)
            andalso same
            andalso nothing_copied
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect("select_all", ok)
end

(* A letter typed over the selection replaces it. *)
fun case_type_replaces(): int = let
    var line = line_with("eski_not")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val _ = press(line, sel, clip, chord(CHAR_LOWER_A), "")
    val r = press(line, sel, clip, letter(CHAR_LOWER_Y), "y")
    val replaced = is_text(line, "y")
    val collapsed = nothing_selected(line, sel)
    val ok = is_edit_changed(r) andalso replaced andalso collapsed
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect("type_replaces_selection", ok)
end

(* Without a selection a letter is appended (the caret is at the end). *)
fun case_type_appends(): int = let
    var line = line_with("eski")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val r = press(line, sel, clip, letter(CHAR_LOWER_Y), "y")
    val appended = is_text(line, "eskiy")
    val ok = is_edit_changed(r) andalso appended
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect("type_appends", ok)
end

(* Backspace and Delete remove the selection: the user's "select all and delete". *)
fun case_delete_selection(k: Key, name: string): int = let
    var line = line_with("eski_not")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val _ = press(line, sel, clip, chord(CHAR_LOWER_A), "")
    val r = press(line, sel, clip, named(k), "")
    val emptied = is_text(line, "")
    val collapsed = nothing_selected(line, sel)
    val ok = is_edit_changed(r) andalso emptied andalso collapsed
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect(name, ok)
end

(* Without a selection Backspace removes the last character (whole UTF-8), Delete nothing. *)
fun case_keys_without_selection(): int = let
    var line = line_with("aç")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val del = press(line, sel, clip, named(KeyDelete), "")
    val after_delete = is_text(line, "aç")
    val back = press(line, sel, clip, named(KeyBackspace), "")
    val after_back = is_text(line, "a")
    val ok = is_edit_none(del) andalso after_delete andalso is_edit_changed(back) andalso after_back
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect("keys_without_selection", ok)
end

(* Ctrl+C copies the selection and keeps it; without a selection it copies nothing. *)
fun case_copy(): int = let
    var line = line_with("eski_not")
    var clip = buf_make(8)
    val () = buffer_append_string(clip, "önceki")
    var sel: LineSelection = line_selection_end(line)
    val none = press(line, sel, clip, chord(CHAR_LOWER_C), "")
    val clip_kept = is_text(clip, "önceki")
    val _ = press(line, sel, clip, chord(CHAR_LOWER_A), "")
    val r = press(line, sel, clip, chord(CHAR_LOWER_C), "")
    val copied = is_text(clip, "eski_not")
    val same = is_text(line, "eski_not")
    val whole_selected = all_selected(line, sel)
    val ok =
        is_edit_none(none)
            andalso clip_kept
            andalso is_edit_clip_filled(r)
            andalso not(is_edit_changed(r))
            andalso copied
            andalso same
            andalso whole_selected
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect("copy", ok)
end

(* Ctrl+X copies and removes the selection; without a selection it does nothing. *)
fun case_cut(): int = let
    var line = line_with("eski_not")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val none = press(line, sel, clip, chord(CHAR_LOWER_X), "")
    val line_kept = is_text(line, "eski_not")
    val _ = press(line, sel, clip, chord(CHAR_LOWER_A), "")
    val r = press(line, sel, clip, chord(CHAR_LOWER_X), "")
    val copied = is_text(clip, "eski_not")
    val emptied = is_text(line, "")
    val collapsed = nothing_selected(line, sel)
    val ok =
        is_edit_none(none)
            andalso line_kept
            andalso is_edit_clip_filled(r)
            andalso is_edit_changed(r)
            andalso copied
            andalso emptied
            andalso collapsed
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect("cut", ok)
end

(* Ctrl+V asks for the clipboard; the text arrives later (edit_line_paste). *)
fun case_paste_request(): int = let
    var line = line_with("eski")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val r = press(line, sel, clip, chord(CHAR_LOWER_V), "")
    val same = is_text(line, "eski")
    val ok = is_edit_paste(r) andalso same
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect("paste_request", ok)
end

(* The pasted text replaces the selection, its line breaks made one line. *)
fun case_paste_lines(): int = let
    var line = line_with("eski_not")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val _ = press(line, sel, clip, chord(CHAR_LOWER_A), "")
    val r = paste(line, sel, "\r\n\nyeni\r\nad\nson\rek\n\r\n")
    val one_line = is_text(line, "yeni ad son ek")
    val collapsed = nothing_selected(line, sel)
    val ok = is_edit_changed(r) andalso one_line andalso collapsed
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect("paste_lines", ok)
end

(* Without a selection the paste is appended; control bytes are dropped, UTF-8 kept. *)
fun case_paste_appends(): int = let
    var line = line_with("a")
    var sel: LineSelection = line_selection_end(line)
    val r = paste(line, sel, "b\tç\001d")
    val appended = is_text(line, "abçd")
    val ok = is_edit_changed(r) andalso appended
    val () = buf_free(line)
in
    expect("paste_appends", ok)
end

(* A paste of nothing but line breaks changes nothing and keeps the selection. *)
fun case_paste_empty(): int = let
    var line = line_with("eski")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val _ = press(line, sel, clip, chord(CHAR_LOWER_A), "")
    val r = paste(line, sel, "\n\r\n")
    val same = is_text(line, "eski")
    val whole_selected = all_selected(line, sel)
    val ok = is_edit_none(r) andalso same andalso whole_selected
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect("paste_empty", ok)
end

(* A caret key ends the selection; a key that types nothing keeps it. *)
fun case_selection_keys(): int = let
    var line = line_with("eski")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val _ = press(line, sel, clip, chord(CHAR_LOWER_A), "")
    val alone = press(line, sel, clip, shift_alone(), "")
    val whole_selected = all_selected(line, sel)
    val kept = is_edit_none(alone) andalso whole_selected
    val left = press(line, sel, clip, named(KeyLeft), "")
    val left_same = is_text(line, "eski")
    val left_collapsed = nothing_selected(line, sel)
    val ended = is_edit_none(left) andalso left_collapsed andalso left_same
    val _ = press(line, sel, clip, chord(CHAR_LOWER_A), "")
    val enter = press(line, sel, clip, named(KeyReturn), "")
    val enter_collapsed = nothing_selected(line, sel)
    val submitted = is_edit_submit(enter) andalso enter_collapsed
    val _ = press(line, sel, clip, chord(CHAR_LOWER_A), "")
    val esc = press(line, sel, clip, named(KeyEscape), "")
    val esc_same = is_text(line, "eski")
    val esc_collapsed = nothing_selected(line, sel)
    val cancelled = is_edit_cancel(esc) andalso esc_collapsed andalso esc_same
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect("selection_keys", kept andalso ended andalso submitted andalso cancelled)
end

(* Left / Right step one character and stop at the ends; Home / End go to the ends. The text
   does not change and nothing is selected. *)
fun case_caret_ascii(): int = let
    var line = line_with("abc")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val r = press(line, sel, clip, named(KeyLeft), "")
    val caret2 = caret_is(line, sel, 2)
    val at2 = is_edit_none(r) andalso caret2
    val _ = press(line, sel, clip, named(KeyLeft), "")
    val _ = press(line, sel, clip, named(KeyLeft), "")
    val at0 = caret_is(line, sel, 0)
    val _ = press(line, sel, clip, named(KeyLeft), "")
    val start_stays = caret_is(line, sel, 0)
    val _ = press(line, sel, clip, named(KeyRight), "")
    val at1 = caret_is(line, sel, 1)
    val _ = press(line, sel, clip, named(KeyEnd), "")
    val at_end = caret_is(line, sel, 3)
    val _ = press(line, sel, clip, named(KeyRight), "")
    val end_stays = caret_is(line, sel, 3)
    val _ = press(line, sel, clip, named(KeyHome), "")
    val home = caret_is(line, sel, 0)
    val same = is_text(line, "abc")
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect(
        "caret_ascii",
        at2
            andalso at0
            andalso start_stays
            andalso at1
            andalso at_end
            andalso end_stays
            andalso home
            andalso same
    )
end

(* The caret steps over whole UTF-8 characters: two-byte letters and a four-byte emoji. *)
fun case_caret_multibyte(): int = let
    var line = line_with("ğüş")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val _ = press(line, sel, clip, named(KeyLeft), "")
    val at4 = caret_is(line, sel, 4)
    val _ = press(line, sel, clip, named(KeyLeft), "")
    val at2 = caret_is(line, sel, 2)
    val _ = press(line, sel, clip, named(KeyRight), "")
    val back4 = caret_is(line, sel, 4)
    val () = buf_free(line)
    var emoji = line_with("a😀b")
    var esel: LineSelection = line_selection_end(emoji)
    val _ = press(emoji, esel, clip, named(KeyLeft), "")
    val e5 = caret_is(emoji, esel, 5)
    val _ = press(emoji, esel, clip, named(KeyLeft), "")
    val e1 = caret_is(emoji, esel, 1)
    val _ = press(emoji, esel, clip, named(KeyRight), "")
    val e5_again = caret_is(emoji, esel, 5)
    val () = buf_free(emoji)
    val () = buf_free(clip)
in
    expect("caret_multibyte", at4 andalso at2 andalso back4 andalso e5 andalso e1 andalso e5_again)
end

(* What is typed goes in at the caret, which moves after it: the rename field after Left. *)
fun case_type_at_caret(): int = let
    var line = line_with("ikinci")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val _ = press(line, sel, clip, named(KeyLeft), "")
    val _ = press(line, sel, clip, named(KeyLeft), "")
    val _ = press(line, sel, clip, named(KeyLeft), "")
    val r = press(line, sel, clip, letter(CHAR_LOWER_Y), "X")
    val inserted_at = line_is(line, sel, "ikiXnci", 4)
    val inserted = is_edit_changed(r) andalso inserted_at
    val _ = press(line, sel, clip, named(KeyHome), "")
    val _ = press(line, sel, clip, letter(CHAR_LOWER_Y), "ğ")
    val at_start = line_is(line, sel, "ğikiXnci", 2)
    val _ = paste(line, sel, "ab")
    val pasted = line_is(line, sel, "ğabikiXnci", 4)
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect("type_at_caret", inserted andalso at_start andalso pasted)
end

(* Backspace removes the character before the caret, Delete the one after it (whole UTF-8);
   neither does anything past its end of the text. *)
fun case_delete_at_caret(): int = let
    var line = line_with("ağb")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val _ = press(line, sel, clip, named(KeyHome), "")
    val _ = press(line, sel, clip, named(KeyRight), "")
    val del = press(line, sel, clip, named(KeyDelete), "")
    val deleted_at = line_is(line, sel, "ab", 1)
    val deleted = is_edit_changed(del) andalso deleted_at
    val back = press(line, sel, clip, named(KeyBackspace), "")
    val backed_at = line_is(line, sel, "b", 0)
    val backed = is_edit_changed(back) andalso backed_at
    val back0 = press(line, sel, clip, named(KeyBackspace), "")
    val start_at = line_is(line, sel, "b", 0)
    val start_kept = is_edit_none(back0) andalso start_at
    val _ = press(line, sel, clip, named(KeyEnd), "")
    val del_end = press(line, sel, clip, named(KeyDelete), "")
    val end_at = line_is(line, sel, "b", 1)
    val end_kept = is_edit_none(del_end) andalso end_at
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect("delete_at_caret", deleted andalso backed andalso start_kept andalso end_kept)
end

(* Shift with Left / Right / Home / End selects part of the text; copy, typing and cut act on
   that part only. *)
fun case_shift_selection(): int = let
    var line = line_with("eski_not")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val _ = press(line, sel, clip, named(KeyHome), "")
    val _ = press(line, sel, clip, shifted(KeyRight), "")
    val _ = press(line, sel, clip, shifted(KeyRight), "")
    val _ = press(line, sel, clip, shifted(KeyRight), "")
    val r = press(line, sel, clip, shifted(KeyRight), "")
    val first_four = selection_is(line, sel, 4, 0)
    val unchanged = is_text(line, "eski_not")
    val selected = is_edit_none(r) andalso first_four andalso unchanged
    val c = press(line, sel, clip, chord(CHAR_LOWER_C), "")
    val clip_eski = is_text(clip, "eski")
    val still_four = selection_is(line, sel, 4, 0)
    val copied = is_edit_clip_filled(c) andalso clip_eski andalso still_four
    val _ = press(line, sel, clip, letter(CHAR_LOWER_Y), "yeni")
    val replaced = line_is(line, sel, "yeni_not", 4)
    val _ = press(line, sel, clip, shifted(KeyEnd), "")
    val to_end = selection_is(line, sel, 8, 4)
    val x = press(line, sel, clip, chord(CHAR_LOWER_X), "")
    val clip_not = is_text(clip, "_not")
    val cut_at = line_is(line, sel, "yeni", 4)
    val cut = is_edit_changed(x) andalso clip_not andalso cut_at
    val _ = press(line, sel, clip, shifted(KeyLeft), "")
    val _ = press(line, sel, clip, shifted(KeyHome), "")
    val to_home = selection_is(line, sel, 0, 4)
    val _ = paste(line, sel, "ad")
    val pasted = line_is(line, sel, "ad", 2)
    val () = buf_free(line)
    var word = line_with("ğüş")
    var wsel: LineSelection = line_selection_end(word)
    val _ = press(word, wsel, clip, shifted(KeyLeft), "")
    val one_char = selection_is(word, wsel, 4, 6)
    val _ = press(word, wsel, clip, named(KeyBackspace), "")
    val removed = line_is(word, wsel, "ğü", 4)
    val () = buf_free(word)
    val () = buf_free(clip)
in
    expect(
        "shift_selection",
        selected
            andalso copied
            andalso replaced
            andalso to_end
            andalso cut
            andalso to_home
            andalso pasted
            andalso one_char
            andalso removed
    )
end

(* Without Shift an arrow ends a selection: Left at its start, Right at its end. *)
fun case_arrow_ends_selection(): int = let
    var line = line_with("abcd")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val _ = press(line, sel, clip, chord(CHAR_LOWER_A), "")
    val _ = press(line, sel, clip, named(KeyRight), "")
    val right = caret_is(line, sel, 4)
    val _ = press(line, sel, clip, shifted(KeyLeft), "")
    val _ = press(line, sel, clip, shifted(KeyLeft), "")
    val _ = press(line, sel, clip, named(KeyLeft), "")
    val left = caret_is(line, sel, 2)
    val _ = press(line, sel, clip, shifted(KeyRight), "")
    val _ = press(line, sel, clip, named(KeyRight), "")
    val right_end = caret_is(line, sel, 3)
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect("arrow_ends_selection", right andalso left andalso right_end)
end

(* An empty text: no key moves the caret or removes anything; typing still works. *)
fun case_empty_text(): int = let
    var line = line_with("")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val l = press(line, sel, clip, named(KeyLeft), "")
    val rt = press(line, sel, clip, named(KeyRight), "")
    val s = press(line, sel, clip, shifted(KeyHome), "")
    val b = press(line, sel, clip, named(KeyBackspace), "")
    val d = press(line, sel, clip, named(KeyDelete), "")
    val c = press(line, sel, clip, chord(CHAR_LOWER_C), "")
    val empty_at = line_is(line, sel, "", 0)
    val still =
        is_edit_none(l)
            andalso is_edit_none(rt)
            andalso is_edit_none(s)
            andalso is_edit_none(b)
            andalso is_edit_none(d)
            andalso is_edit_none(c)
            andalso empty_at
    val _ = press(line, sel, clip, letter(CHAR_LOWER_Y), "y")
    val typed = line_is(line, sel, "y", 1)
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect("empty_text", still andalso typed)
end

(* A selection left from a longer text (the field's text was replaced under it) reads as the
   end of the text. *)
fun case_selection_beyond_text(): int = let
    var line = line_with("ab")
    var clip = buf_make(8)
    var sel: LineSelection = @{caret = 9, mark = 7}
    val at_end = caret_is(line, sel, 2)
    val _ = press(line, sel, clip, letter(CHAR_LOWER_Y), "c")
    val appended = line_is(line, sel, "abc", 3)
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect("selection_beyond_text", at_end andalso appended)
end

(* Ctrl with Left / Right passes a word and its blanks as in the note: to the left the blanks then
   the word, to the right the word then the blanks; a multi-byte word is one word. *)
fun case_word_motion(): int = let
    var line = line_with("bir iki-üç  dört")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val _ = press(line, sel, clip, ctrl_key(KeyLeft), "")
    val l1 = caret_is(line, sel, 14)
    val _ = press(line, sel, clip, ctrl_key(KeyLeft), "")
    val l2 = caret_is(line, sel, 8)
    val _ = press(line, sel, clip, ctrl_key(KeyLeft), "")
    val l3 = caret_is(line, sel, 7)
    val _ = press(line, sel, clip, ctrl_key(KeyLeft), "")
    val _ = press(line, sel, clip, ctrl_key(KeyLeft), "")
    val _ = press(line, sel, clip, ctrl_key(KeyLeft), "")
    val start = caret_is(line, sel, 0)
    val _ = press(line, sel, clip, ctrl_key(KeyRight), "")
    val r1 = caret_is(line, sel, 4)
    val _ = press(line, sel, clip, ctrl_key(KeyRight), "")
    val _ = press(line, sel, clip, ctrl_key(KeyRight), "")
    val _ = press(line, sel, clip, ctrl_key(KeyRight), "")
    val r4 = caret_is(line, sel, 14)
    val _ = press(line, sel, clip, ctrl_key(KeyRight), "")
    val _ = press(line, sel, clip, ctrl_key(KeyRight), "")
    val finish = caret_is(line, sel, 19)
    val _ = press(line, sel, clip, ctrl_key(KeyHome), "")
    val home = caret_is(line, sel, 0)
    val _ = press(line, sel, clip, ctrl_key(KeyEnd), "")
    val to_end = caret_is(line, sel, 19)
    val unchanged = is_text(line, "bir iki-üç  dört")
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect(
        "word_motion",
        l1
            andalso l2
            andalso l3
            andalso start
            andalso r1
            andalso r4
            andalso finish
            andalso home
            andalso to_end
            andalso unchanged
    )
end

(* With Shift the same steps select; a plain word step drops the selection and goes on from the
   caret. *)
fun case_word_selection(): int = let
    var line = line_with("bir iki")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val _ = press(line, sel, clip, ctrl_shift_key(KeyLeft), "")
    val one = selection_is(line, sel, 4, 7)
    val _ = press(line, sel, clip, ctrl_key(KeyLeft), "")
    val dropped = caret_is(line, sel, 0)
    val _ = press(line, sel, clip, ctrl_shift_key(KeyRight), "")
    val on = selection_is(line, sel, 4, 0)
    val _ = press(line, sel, clip, ctrl_shift_key(KeyEnd), "")
    val to_end = selection_is(line, sel, 7, 0)
    val _ = press(line, sel, clip, named(KeyRight), "")
    val _ = press(line, sel, clip, ctrl_shift_key(KeyHome), "")
    val to_home = selection_is(line, sel, 0, 7)
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect("word_selection", one andalso dropped andalso on andalso to_end andalso to_home)
end

(* Ctrl with Backspace / Delete removes the word before / after the caret, or the selection;
   nothing at the end it goes to. *)
fun case_word_delete(): int = let
    var line = line_with("bir iki üç")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    val b = press(line, sel, clip, ctrl_key(KeyBackspace), "")
    val back = line_is(line, sel, "bir iki ", 8)
    val _ = press(line, sel, clip, named(KeyHome), "")
    val none = press(line, sel, clip, ctrl_key(KeyBackspace), "")
    val d = press(line, sel, clip, ctrl_key(KeyDelete), "")
    val ahead = line_is(line, sel, "iki ", 0)
    val _ = press(line, sel, clip, shifted(KeyRight), "")
    val s = press(line, sel, clip, ctrl_key(KeyDelete), "")
    val selection = line_is(line, sel, "ki ", 0)
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect(
        "word_delete",
        is_edit_changed(b)
            andalso back
            andalso is_edit_none(none)
            andalso is_edit_changed(d)
            andalso ahead
            andalso is_edit_changed(s)
            andalso selection
    )
end

(* A rebound key means the same in the box as in the note; a key bound to a command a line does
   not have does nothing. *)
fun case_rebound_key(): int = let
    var line = line_with("bir iki")
    var clip = buf_make(8)
    var sel: LineSelection = line_selection_end(line)
    var km: Keymap = keymap_empty()
    val () = keymap_load_defaults(km)
    val bound = keymap_bind(km, keymap_seq(KEYMOD_CTRL, CHAR_LOWER_B, 0, 0), CMD_WORD_LEFT)
    val _ = press_under(line, sel, clip, km, chord(CHAR_LOWER_B), "")
    val moved = caret_is(line, sel, 4)
    val s = press_under(line, sel, clip, km, chord(CHAR_LOWER_S), "")
    val still = line_is(line, sel, "bir iki", 4)
    val () = keymap_free(km)
    val () = buf_free(line)
    val () = buf_free(clip)
in
    expect("rebound_key", bound andalso moved andalso is_edit_none(s) andalso still)
end

(* Left on the screen: beside Arabic it goes on in the text when the caret is drawn at its glyph,
   and back where it is drawn by the width before it; beside latin both go back. *)
fun left_goes(text: string, arrows: LineArrows, from: Nat, at: int): bool = let
    var line = line_with(text)
    var clip = buf_make(8)
    var sel: LineSelection = @{caret = from, mark = from}
    var km: Keymap = keymap_empty()
    val () = keymap_load_defaults(km)
    val none = bytes_of("")
    val k = named(KeyLeft)
    val _ = edit_line(line, sel, clip, km, arrows, k, none)
    val () = key_press_free(k)
    val ok = caret_is(line, sel, at)
    val () = bufn_free(none)
    val () = keymap_free(km)
    val () = buf_free(line)
    val () = buf_free(clip)
in
    ok
end

fun case_arrows(): int = let
    val arabic = "\330\250\330\252\330\253"
    val on = left_goes(arabic, ArrowsOnScreen, 2, 4)
    val back = left_goes(arabic, ArrowsByText, 2, 0)
    val latin = left_goes("abc", ArrowsOnScreen, 2, 1) andalso left_goes("abc", ArrowsByText, 2, 1)
in
    expect("arrows", on andalso back andalso latin)
end

implement main0() = let
    val before = mem_live()
    val errors =
        case_select_all()
            + case_type_replaces()
            + case_type_appends()
            + case_delete_selection(KeyBackspace, "backspace_selection")
            + case_delete_selection(KeyDelete, "delete_selection")
            + case_keys_without_selection()
            + case_copy()
            + case_cut()
            + case_paste_request()
            + case_paste_lines()
            + case_paste_appends()
            + case_paste_empty()
            + case_selection_keys()
            + case_caret_ascii()
            + case_caret_multibyte()
            + case_type_at_caret()
            + case_delete_at_caret()
            + case_shift_selection()
            + case_arrow_ends_selection()
            + case_empty_text()
            + case_selection_beyond_text()
            + case_word_motion()
            + case_word_selection()
            + case_word_delete()
            + case_rebound_key()
            + case_arrows()
    val balanced = ieq(before, mem_live())
    val () = println!("event=line_edit_contracts cases=26 errors=", errors, " balanced=", balanced)
in
    if igt(errors, 0) orelse not(balanced) then
        exit(1)
    else
        ()
end
