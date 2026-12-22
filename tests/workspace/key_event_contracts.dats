(* The application's key path without a display: app_key changes the state with no X platform
   (Plat) and no renderer (Rend) and returns what the shell must do (KeyEffects); app_paste
   brings the selection text a paste asked for. The cases walk the one-line fields and the
   note the way a user does: the file tree's rename field, the search query, a new note made
   from the keyboard and typed into, then the rename field again with that note open.

   Each key is checked twice: its state change (the field's or the note's text, the clip
   buffer) and its effects (Ctrl+C asks to own the selection, Ctrl+V asks for the clipboard,
   Up is left to the renderer's rows, anything else asks for nothing). The paste text must
   reach the field that asked for it and no other. A failed case prints its name. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "mem.sats"
staload "flag.sats"
staload "os/cstr.sats"
staload "os/fs.sats"
staload "os/fs_buf.sats"
staload "os/selftest_fixture.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "core_platform/input.sats"
staload "data_font/resources/font.sats"
staload "data_text/source/text_source.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/application/ui.sats"
staload "core_runtime/text_engine_startup.sats"
#include "support/test_text_scan.hats"

(* The tree's first row: the vault holds alpha.md, then beta.md made by a case. *)
macdef ALPHA_ROW = 0

(* ---- Key presses ------------------------------------------------------------------ *)

fun no_mods(): Mods = @{ctrl = false, shift = false, alt = false}

fun ctrl_mods(): Mods = @{ctrl = true, shift = false, alt = false}

(* Ctrl with a letter: it types nothing. *)
fun chord(c: KeyChar): KeyPress = KeyPressOf(c, Some_vt(c), ctrl_mods())

(* A letter without a modifier: what it types comes as the text of the press. *)
fun letter(c: KeyChar): KeyPress = KeyPressOf(c, Some_vt(c), no_mods())

fun named(k: Key): KeyPress = KeyPressOf(key_code(k), None_vt(), no_mods())

fun line_with(s: string): Buf = let
    var b = buf_make(16)
    val () = buffer_append_string(b, s)
in
    b
end

fun bytes_of(s: string): [n:nat] BufN(n) = buf_index_open(line_with(s))

(* ---- What a key is expected to leave to the shell ---------------------------------- *)

datatype Expected =
    | AsksNothing
    | OwnsSelection
    | AsksPaste
    | MovesUp

fun effects_are(fx: KeyEffects, e: Expected): bool = let
    val own = is_on(fx.own_selection)
    val paste = is_on(fx.request_paste)
    val still = is_cmd(fx.vertical, CMD_NONE)
in
    case+ e of
    | AsksNothing() => not(own) andalso not(paste) andalso still
    | OwnsSelection() => own andalso not(paste) andalso still
    | AsksPaste() => not(own) andalso paste andalso still
    | MovesUp() => not(own) andalso not(paste) andalso is_cmd(fx.vertical, CMD_CARET_UP)
end

fun expect(name: string, ok: bool): int =
    if ok then
        0
    else let
        val () = println!("event=key_event case=", name, " status=failed")
    in
        1
    end

(* One key press and the text it typed; 1 when its effects are not the expected ones. *)
fun press(
    pf: !Ingress | a: !App,
    f: !Font,
    k: KeyPress,
    typed: string,
    e: Expected,
    name: string
): int = let
    val text = bytes_of(typed)
    val fx = app_key(pf | a, f, k, text)
    val () = bufn_free(text)
    val () = key_press_free(k)
in
    expect(name, effects_are(fx, e))
end

(* A letter that types itself and asks nothing of the shell. *)
fun type_letter(pf: !Ingress | a: !App, f: !Font, c: KeyChar, typed: string, name: string): int =
    press(pf | a, f, letter(c), typed, AsksNothing, name)

(* The paste text arrives (EvPaste). *)
fun paste_arrives(pf: !Ingress | a: !App, s: string): void = app_paste(pf | a, bytes_of(s))

fun is_text(b: !Buf, s: string): bool =
    case+ strlen_of(s) of
    | ~StrlenFits(n) => ieq(buf_len(b), n) andalso (ieq(n, 0) orelse test_text_token_is(b, 0, n, s))
    | ~StrlenTooLong() => false

(* Whether b holds s; when not, the text found is printed with the case. *)
fun text_matches(b: !Buf, s: string, name: string): bool = let
    val same = is_text(b, s)
    val () =
        if same then
            ()
        else
            println!("event=key_event case=", name, " text=", buffer_c_string(b), " expected=", s)
in
    same
end

(* 1 when the text is not s. *)
fun text_is(a: !App, which: AppText, s: string, name: string): int = let
    var out = buf_make(16)
    val () = app_text(a, which, out)
    val same = text_matches(out, s, name)
    val () = buf_free(out)
in
    expect(name, same)
end

(* ---- The cases ----------------------------------------------------------------------- *)

(* The rename field of alpha.md: select all, type over it, move the caret, copy, paste. *)
fun rename_field(pf: !Ingress | a: !App, f: !Font): int = let
    val () = app_tree_rename_begin(pf | a, ALPHA_ROW)
    val opened = text_is(a, AppTextPrompt, "alpha", "rename_opens_with_name")
    val all = press(pf | a, f, chord(CHAR_LOWER_A), "", AsksNothing, "rename_ctrl_a")
    val b = type_letter(pf | a, f, CHAR_LOWER_B, "b", "rename_type_b")
    val c = type_letter(pf | a, f, CHAR_LOWER_C, "c", "rename_type_c")
    val replaced = text_is(a, AppTextPrompt, "bc", "rename_typing_replaces_selection")
    val left = press(pf | a, f, named(KeyLeft), "", AsksNothing, "rename_left")
    val x = type_letter(pf | a, f, CHAR_LOWER_X, "x", "rename_type_x")
    val right = press(pf | a, f, named(KeyRight), "", AsksNothing, "rename_right")
    val y = type_letter(pf | a, f, CHAR_LOWER_Y, "y", "rename_type_y")
    val moved = text_is(a, AppTextPrompt, "bxcy", "rename_left_right_place_caret")
    val all2 = press(pf | a, f, chord(CHAR_LOWER_A), "", AsksNothing, "rename_ctrl_a_again")
    val copy = press(pf | a, f, chord(CHAR_LOWER_C), "", OwnsSelection, "rename_ctrl_c_owns")
    val copied = text_is(a, AppTextClip, "bxcy", "rename_ctrl_c_fills_clip")
    val unchanged = text_is(a, AppTextPrompt, "bxcy", "rename_ctrl_c_keeps_text")
    val end_key = press(pf | a, f, named(KeyEnd), "", AsksNothing, "rename_end")
    val paste = press(pf | a, f, chord(CHAR_LOWER_V), "", AsksPaste, "rename_ctrl_v_asks")
    val waits = text_is(a, AppTextPrompt, "bxcy", "rename_paste_waits")
    val () = paste_arrives(pf | a, "Z")
    val pasted = text_is(a, AppTextPrompt, "bxcyZ", "rename_paste_goes_to_rename")
    val query = text_is(a, AppTextQuery, "", "rename_paste_not_in_query")
    val esc = press(pf | a, f, named(KeyEscape), "", AsksNothing, "rename_escape")
    val closed = text_is(a, AppTextPrompt, "", "rename_escape_closes")
in
    opened
        + all
        + b
        + c
        + replaced
        + left
        + x
        + right
        + y
        + moved
        + all2
        + copy
        + copied
        + unchanged
        + end_key
        + paste
        + waits
        + pasted
        + query
        + esc
        + closed
end

(* The search query (Ctrl+P): typing, the caret, copy, and a paste at the caret. *)
fun search_query(pf: !Ingress | a: !App, f: !Font): int = let
    val open_search = press(pf | a, f, chord(CHAR_LOWER_P), "", AsksNothing, "search_ctrl_p")
    val q = type_letter(pf | a, f, CHAR_LOWER_Q, "q", "search_type_q")
    val r = type_letter(pf | a, f, CHAR_LOWER_R, "r", "search_type_r")
    val typed = text_is(a, AppTextQuery, "qr", "search_typing_goes_to_query")
    val all = press(pf | a, f, chord(CHAR_LOWER_A), "", AsksNothing, "search_ctrl_a")
    val copy = press(pf | a, f, chord(CHAR_LOWER_C), "", OwnsSelection, "search_ctrl_c_owns")
    val copied = text_is(a, AppTextClip, "qr", "search_ctrl_c_fills_clip")
    val end_key = press(pf | a, f, named(KeyEnd), "", AsksNothing, "search_end")
    val left = press(pf | a, f, named(KeyLeft), "", AsksNothing, "search_left")
    val paste = press(pf | a, f, chord(CHAR_LOWER_V), "", AsksPaste, "search_ctrl_v_asks")
    val () = paste_arrives(pf | a, "W")
    val pasted = text_is(a, AppTextQuery, "qWr", "search_paste_goes_to_query_at_caret")
    val prompt = text_is(a, AppTextPrompt, "", "search_paste_not_in_prompt")
    val esc = press(pf | a, f, named(KeyEscape), "", AsksNothing, "search_escape")
in
    open_search
        + q
        + r
        + typed
        + all
        + copy
        + copied
        + end_key
        + left
        + paste
        + pasted
        + prompt
        + esc
end

(* A new note from the keyboard (Ctrl+N, a name, Enter): the editor takes the keys. *)
fun new_note(pf: !Ingress | a: !App, f: !Font): int = let
    val ask = press(pf | a, f, chord(CHAR_LOWER_N), "", AsksNothing, "note_ctrl_n")
    val b = type_letter(pf | a, f, CHAR_LOWER_B, "b", "note_name_b")
    val e = type_letter(pf | a, f, CHAR_LOWER_E, "e", "note_name_e")
    val t = type_letter(pf | a, f, CHAR_LOWER_T, "t", "note_name_t")
    val a2 = type_letter(pf | a, f, CHAR_LOWER_A, "a", "note_name_a")
    val named_prompt = text_is(a, AppTextPrompt, "beta", "note_name_in_prompt")
    val enter = press(pf | a, f, named(KeyReturn), "", AsksNothing, "note_enter")
    val made = text_is(a, AppTextNote, "", "note_opens_empty")
    val prompt = text_is(a, AppTextPrompt, "", "note_prompt_closes")
in
    ask + b + e + t + a2 + named_prompt + enter + made + prompt
end

(* The same keys in the focused note go to the note. *)
fun note_keys(pf: !Ingress | a: !App, f: !Font): int = let
    val h = type_letter(pf | a, f, CHAR_LOWER_H, "h", "doc_type_h")
    val e = type_letter(pf | a, f, CHAR_LOWER_E, "e", "doc_type_e")
    val l1 = type_letter(pf | a, f, CHAR_LOWER_L, "l", "doc_type_l")
    val l2 = type_letter(pf | a, f, CHAR_LOWER_L, "l", "doc_type_l2")
    val o = type_letter(pf | a, f, CHAR_LOWER_O, "o", "doc_type_o")
    val typed = text_is(a, AppTextNote, "hello", "doc_typing_goes_to_note")
    val all = press(pf | a, f, chord(CHAR_LOWER_A), "", AsksNothing, "doc_ctrl_a")
    val copy = press(pf | a, f, chord(CHAR_LOWER_C), "", OwnsSelection, "doc_ctrl_c_owns")
    val copied = text_is(a, AppTextClip, "hello", "doc_ctrl_c_fills_clip")
    val end_key = press(pf | a, f, named(KeyEnd), "", AsksNothing, "doc_end")
    val left = press(pf | a, f, named(KeyLeft), "", AsksNothing, "doc_left")
    val x = type_letter(pf | a, f, CHAR_LOWER_X, "x", "doc_type_x")
    val right = press(pf | a, f, named(KeyRight), "", AsksNothing, "doc_right")
    val moved = text_is(a, AppTextNote, "hellxo", "doc_left_right_place_caret")
    val paste = press(pf | a, f, chord(CHAR_LOWER_V), "", AsksPaste, "doc_ctrl_v_asks")
    val waits = text_is(a, AppTextNote, "hellxo", "doc_paste_waits")
    val () = paste_arrives(pf | a, "Y")
    val pasted = text_is(a, AppTextNote, "hellxoY", "doc_paste_goes_to_note")
    val prompt = text_is(a, AppTextPrompt, "", "doc_paste_not_in_prompt")
    val query = text_is(a, AppTextQuery, "qWr", "doc_paste_not_in_query")
    val up = press(pf | a, f, named(KeyUp), "", MovesUp, "doc_up_left_to_rows")
in
    h
        + e
        + l1
        + l2
        + o
        + typed
        + all
        + copy
        + copied
        + end_key
        + left
        + x
        + right
        + moved
        + paste
        + waits
        + pasted
        + prompt
        + query
        + up
end

(* The rename field again while the note is open: the paste goes to the field, not the note. *)
fun rename_over_note(pf: !Ingress | a: !App, f: !Font): int = let
    val () = app_tree_rename_begin(pf | a, ALPHA_ROW)
    val opened = text_is(a, AppTextPrompt, "alpha", "rename_again_opens")
    val paste = press(pf | a, f, chord(CHAR_LOWER_V), "", AsksPaste, "rename_again_ctrl_v_asks")
    val () = paste_arrives(pf | a, "Q")
    val pasted = text_is(a, AppTextPrompt, "alphaQ", "rename_again_paste_goes_to_rename")
    val note = text_is(a, AppTextNote, "hellxoY", "rename_again_note_untouched")
    val typed = type_letter(pf | a, f, CHAR_LOWER_Z, "z", "rename_again_type_z")
    val field = text_is(a, AppTextPrompt, "alphaQz", "rename_again_typing_goes_to_rename")
    val note2 = text_is(a, AppTextNote, "hellxoY", "rename_again_typing_not_in_note")
    val esc = press(pf | a, f, named(KeyEscape), "", AsksNothing, "rename_again_escape")
in
    opened + paste + pasted + note + typed + field + note2 + esc
end

fun cases(pf: !Ingress | a: !App, f: !Font): int = let
    val rename = rename_field(pf | a, f)
    val search = search_query(pf | a, f)
    val made = new_note(pf | a, f)
    val note = note_keys(pf | a, f)
    val again = rename_over_note(pf | a, f)
in
    rename + search + made + note + again
end

(* ---- The vault and the application ------------------------------------------------ *)

(* The configuration is the fixture's (selftest_fixture_open sets ANTHRACITE_CONFIG_DIR when it
   is not set); a configuration from outside would be written by the session, so it is refused. *)
fun own_config(root: string): bool = ieq(c_strcmp(c_getenv("ANTHRACITE_CONFIG_DIR"), root), 0)

fun make_vault(root: string): Buf = let
    val vault = selftest_fixture_path(root, "vault")
    val made = fs_mkdir(buf_cstr(vault))
    val () =
        if ieq(made, 0) then
            ()
        else
            println!("event=key_event status=failed reason=mkdir")
    val note = selftest_fixture_path(buf_cstr(vault), "alpha.md")
    val text = line_with("alpha\n")
    val written = fs_write_buf(buf_cstr(note), text, buf_len(text))
    val () =
        if ieq(written, 1) then
            ()
        else
            println!("event=key_event status=failed reason=vault")
    val () = buf_free(text)
    val () = buf_free(note)
in
    vault
end

fun run(pf: !Ingress | root: string): int = let
    val vault = make_vault(root)
    val a = app_open(pf | buf_cstr(vault))
    val f = font_open()
    val ready = engine_ready(workspace_font_start(pf | f))
    val errors = (
        if ready then
            cases(pf | a, f)
        else
            expect("text_engine", false)
    ): int
    val () = font_free(f)
    val () = app_free(pf | a)
    val () = buf_free(vault)
in
    errors
end

implement main0() = let
    val (pf | ()) = ingress_open()
    var root: Buf = buf_make(1)
    val opened = selftest_fixture_open(root)
    val errors = (
        if not(opened) then
            expect("fixture", false)
        else if not(own_config(buf_cstr(root))) then
            expect("config_dir_is_the_fixture", false)
        else
            run(pf | buf_cstr(root))
    ): int
    val () = buf_free(root)
    prval () = ingress_close(pf)
    val () = println!("event=key_event_contracts errors=", errors)
in
    if errors > 0 then exit(1) else ()
end
