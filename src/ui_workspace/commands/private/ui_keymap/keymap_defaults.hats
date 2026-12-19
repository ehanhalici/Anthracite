(* A default single-chord binding: the constants are proven in range here, at compile time. *)
fn km_def{m,k:nat | m <= KEYMAP_MODS_MAX; k <= KEYMAP_KEY_MAX}(
    km: &Keymap >> Keymap,
    m: int(m),
    k: int(k),
    cmd: Cmd
):<1> void = let
    (* the defaults are a few dozen entries bound into an empty table, far below KEYMAP_MAX *)
    val _ = keymap_bind(km, keymap_seq(m, k, 0, 0), cmd)
in
end

fn km_defaults_edit(km: &Keymap >> Keymap):<1> void = let
    val () = km_def(km, KEYMOD_CTRL, CHAR_LOWER_Z, CMD_UNDO)
    val () = km_def(km, KEYMOD_CTRL + KEYMOD_SHIFT, CHAR_LOWER_Z, CMD_REDO)
    val () = km_def(km, KEYMOD_CTRL, CHAR_LOWER_Y, CMD_REDO)
    val () = km_def(km, KEYMOD_CTRL, CHAR_LOWER_S, CMD_SAVE)
    val () = km_def(km, KEYMOD_CTRL, CHAR_LOWER_A, CMD_SELECT_ALL)
    val () = km_def(km, KEYMOD_CTRL, CHAR_LOWER_C, CMD_COPY)
    val () = km_def(km, KEYMOD_CTRL, CHAR_LOWER_X, CMD_CUT)
    val () = km_def(km, KEYMOD_CTRL, CHAR_LOWER_V, CMD_PASTE)
    val () = km_def(km, KEYMOD_CTRL, CHAR_LOWER_B, CMD_WRAP_BOLD)
    val () = km_def(km, KEYMOD_CTRL, CHAR_LOWER_I, CMD_WRAP_ITALIC)
    val () = km_def(km, KEYMOD_CTRL, CHAR_LOWER_K, CMD_WRAP_WIKILINK)
in
end

fn km_defaults_app(km: &Keymap >> Keymap):<1> void = let
    val () = km_def(km, KEYMOD_CTRL, CHAR_LOWER_F, CMD_OPEN_DOC_SEARCH)
    val () = km_def(km, KEYMOD_CTRL, CHAR_LOWER_P, CMD_OPEN_SEARCH)
    val () = km_def(km, KEYMOD_CTRL, CHAR_LOWER_O, CMD_OPEN_SEARCH)
    val () = km_def(km, KEYMOD_CTRL, CHAR_LOWER_W, CMD_CLOSE_TAB)
    val () = km_def(km, KEYMOD_CTRL, CHAR_LOWER_T, CMD_NEW_TAB)
    val () = km_def(km, KEYMOD_CTRL, CHAR_LOWER_N, CMD_NEW_FILE)
    val () = km_def(km, KEYMOD_CTRL + KEYMOD_SHIFT, CHAR_LOWER_N, CMD_NEW_FOLDER)
    val () = km_def(km, KEYMOD_CTRL, CHAR_LOWER_E, CMD_TOGGLE_VIEW)
    val () = km_def(km, KEYMOD_CTRL, KEYCODE_TAB, CMD_NEXT_TAB)
    val () = km_def(km, KEYMOD_CTRL + KEYMOD_SHIFT, KEYCODE_TAB, CMD_PREV_TAB)
    val () = km_def(km, KEYMOD_ALT, KEYCODE_LEFT, CMD_NAV_BACK)
    val () = km_def(km, KEYMOD_ALT, KEYCODE_RIGHT, CMD_NAV_FORWARD)
    val () = km_def(km, KEYMOD_CTRL, KEYCODE_WHEEL_UP, CMD_DOC_FONT_INCREASE)
    val () = km_def(km, KEYMOD_CTRL, KEYCODE_WHEEL_DOWN, CMD_DOC_FONT_DECREASE)
    val () = km_def(km, KEYMOD_CTRL, CHAR_BACKSLASH, CMD_SPLIT_TOGGLE)
in
end

fn km_defaults_nav_plain(km: &Keymap >> Keymap):<1> void = let
    val () = km_def(km, 0, KEYCODE_ESCAPE, CMD_ESCAPE)
    val () = km_def(km, 0, KEYCODE_LEFT, CMD_CARET_LEFT)
    val () = km_def(km, 0, KEYCODE_RIGHT, CMD_CARET_RIGHT)
    val () = km_def(km, 0, KEYCODE_UP, CMD_CARET_UP)
    val () = km_def(km, 0, KEYCODE_DOWN, CMD_CARET_DOWN)
    val () = km_def(km, 0, KEYCODE_HOME, CMD_CARET_LINE_START)
    val () = km_def(km, 0, KEYCODE_END, CMD_CARET_LINE_END)
    val () = km_def(km, 0, KEYCODE_PAGE_UP, CMD_PAGE_UP)
    val () = km_def(km, 0, KEYCODE_PAGE_DOWN, CMD_PAGE_DOWN)
    val () = km_def(km, 0, KEYCODE_BACKSPACE, CMD_BACKSPACE)
    val () = km_def(km, 0, KEYCODE_DELETE, CMD_DELETE)
    val () = km_def(km, KEYMOD_SHIFT, KEYCODE_BACKSPACE, CMD_BACKSPACE)
    val () = km_def(km, KEYMOD_SHIFT, KEYCODE_DELETE, CMD_DELETE)
    val () = km_def(km, 0, KEYCODE_RETURN, CMD_NEWLINE)
    val () = km_def(km, 0, KEYCODE_TAB, CMD_INDENT)
in
end

fn km_defaults_nav_mod(km: &Keymap >> Keymap):<1> void = let
    val () = km_def(km, KEYMOD_SHIFT, KEYCODE_LEFT, CMD_SELECT_LEFT)
    val () = km_def(km, KEYMOD_SHIFT, KEYCODE_RIGHT, CMD_SELECT_RIGHT)
    val () = km_def(km, KEYMOD_SHIFT, KEYCODE_UP, CMD_SELECT_UP)
    val () = km_def(km, KEYMOD_SHIFT, KEYCODE_DOWN, CMD_SELECT_DOWN)
    val () = km_def(km, KEYMOD_SHIFT, KEYCODE_HOME, CMD_SELECT_LINE_START)
    val () = km_def(km, KEYMOD_SHIFT, KEYCODE_END, CMD_SELECT_LINE_END)
    val () = km_def(km, KEYMOD_SHIFT, KEYCODE_PAGE_UP, CMD_SELECT_PAGE_UP)
    val () = km_def(km, KEYMOD_SHIFT, KEYCODE_PAGE_DOWN, CMD_SELECT_PAGE_DOWN)
    val () = km_def(km, KEYMOD_CTRL, KEYCODE_LEFT, CMD_WORD_LEFT)
    val () = km_def(km, KEYMOD_CTRL, KEYCODE_RIGHT, CMD_WORD_RIGHT)
    val () = km_def(km, KEYMOD_CTRL + KEYMOD_SHIFT, KEYCODE_LEFT, CMD_SELECT_WORD_LEFT)
    val () = km_def(km, KEYMOD_CTRL + KEYMOD_SHIFT, KEYCODE_RIGHT, CMD_SELECT_WORD_RIGHT)
    val () = km_def(km, KEYMOD_CTRL, KEYCODE_BACKSPACE, CMD_DELETE_WORD_LEFT)
    val () = km_def(km, KEYMOD_CTRL, KEYCODE_DELETE, CMD_DELETE_WORD_RIGHT)
    val () = km_def(km, KEYMOD_CTRL, KEYCODE_HOME, CMD_DOC_START)
    val () = km_def(km, KEYMOD_CTRL, KEYCODE_END, CMD_DOC_END)
    val () = km_def(km, KEYMOD_CTRL + KEYMOD_SHIFT, KEYCODE_HOME, CMD_SELECT_DOC_START)
    val () = km_def(km, KEYMOD_CTRL + KEYMOD_SHIFT, KEYCODE_END, CMD_SELECT_DOC_END)
    val () = km_def(km, KEYMOD_CTRL, KEYCODE_UP, CMD_PARA_UP)
    val () = km_def(km, KEYMOD_CTRL, KEYCODE_DOWN, CMD_PARA_DOWN)
    val () = km_def(km, KEYMOD_CTRL + KEYMOD_SHIFT, KEYCODE_UP, CMD_SELECT_PARA_UP)
    val () = km_def(km, KEYMOD_CTRL + KEYMOD_SHIFT, KEYCODE_DOWN, CMD_SELECT_PARA_DOWN)
in
end

implement keymap_load_defaults(km) = let
    val () = keymap_free(km)
    val () = km := keymap_empty()
    val () = km_defaults_edit(km)
    val () = km_defaults_app(km)
    val () = km_defaults_nav_plain(km)
in
    km_defaults_nav_mod(km)
end

fn km_append_json_item(dst: &Buf >> _, key_s: string, cmd_s: string, comma: Toggle):<1> void = let
    val () =
        if is_on(comma) then
            buffer_append_string(dst, ",\n")
        else
            ()
    val () = buffer_append_string(dst, "  {\"key\": \"")
    val () = buffer_append_string(dst, key_s)
    val () = buffer_append_string(dst, "\", \"command\": \"")
    val () = buffer_append_string(dst, cmd_s)
in
    buffer_append_string(dst, "\"}")
end

implement keymap_default_json(dst) = let
    val () = buffer_clear(dst)
    val () = buffer_append_string(dst, "[\n")
    val () = km_append_json_item(dst, "Ctrl+Z", "undo", Off)
    val () = km_append_json_item(dst, "Ctrl+Shift+Z", "redo", On)
    val () = km_append_json_item(dst, "Ctrl+S", "save", On)
    val () = km_append_json_item(dst, "Ctrl+F", "open_doc_search", On)
    val () = km_append_json_item(dst, "Ctrl+P", "open_search", On)
    val () = km_append_json_item(dst, "Ctrl+T", "new_tab", On)
    val () = km_append_json_item(dst, "Ctrl+W", "close_tab", On)
    val () = km_append_json_item(dst, "Ctrl+E", "toggle_view", On)
    val () = km_append_json_item(dst, "Alt+Left", "nav_back", On)
    val () = km_append_json_item(dst, "Alt+Right", "nav_forward", On)
    val () = km_append_json_item(dst, "Ctrl+WheelUp", "doc_font_increase", On)
    val () = km_append_json_item(dst, "Ctrl+WheelDown", "doc_font_decrease", On)
in
    buffer_append_string(dst, "\n]\n")
end
