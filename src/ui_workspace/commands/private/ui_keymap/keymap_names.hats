(* The lower-case form of a byte: an ASCII capital moves 32 up. *)
fun km_lower_byte{c:nat | c <= 255}(c: int(c)): [r:nat | r <= 255] int(r) =
    if c < CHAR_UPPER_A then
        c
    else if c <= CHAR_UPPER_Z then
        c + 32
    else
        c

(* Whether the bytes [st, en) are the text s, capitals and small letters alike. *)
fun km_slice_eq{lo,hi:nat | lo <= hi; hi <= SZ_MAX}(
    b: !Buf,
    st: int(lo),
    en: int(hi),
    s: string
): bool = (en - st) = c_strlen(s) andalso buf_has_str_at(b, st, s, true)

implement keymap_cmd_name(cmd) =
    case+ cmd of
    | CMD_NONE() => ""
    | CMD_CARET_LEFT() => "caret_left"
    | CMD_CARET_RIGHT() => "caret_right"
    | CMD_CARET_UP() => "caret_up"
    | CMD_CARET_DOWN() => "caret_down"
    | CMD_CARET_LINE_START() => "caret_line_start"
    | CMD_CARET_LINE_END() => "caret_line_end"
    | CMD_BACKSPACE() => "backspace"
    | CMD_DELETE() => "delete"
    | CMD_SELECT_ALL() => "select_all"
    | CMD_DELETE_SELECTION() => "delete_selection"
    | CMD_COLLAPSE_SELECTION() => "collapse_selection"
    | CMD_COPY() => "copy"
    | CMD_PASTE() => "paste"
    | CMD_CUT() => "cut"
    | CMD_SAVE() => "save"
    | CMD_UNDO() => "undo"
    | CMD_REDO() => "redo"
    | CMD_WRAP_BOLD() => "wrap_bold"
    | CMD_WRAP_ITALIC() => "wrap_italic"
    | CMD_WRAP_WIKILINK() => "wrap_wikilink"
    | CMD_SELECT_LEFT() => "select_left"
    | CMD_SELECT_RIGHT() => "select_right"
    | CMD_SELECT_UP() => "select_up"
    | CMD_SELECT_DOWN() => "select_down"
    | CMD_SELECT_LINE_START() => "select_line_start"
    | CMD_SELECT_LINE_END() => "select_line_end"
    | CMD_INDENT() => "indent"
    | CMD_NEWLINE() => "newline"
    | CMD_TEXT_INPUT() => ""
    | CMD_OPEN_SEARCH() => "open_search"
    | CMD_CLOSE_TAB() => "close_tab"
    | CMD_NEW_TAB() => "new_tab"
    | CMD_NEW_FILE() => "new_file"
    | CMD_NEW_FOLDER() => "new_folder"
    | CMD_TOGGLE_VIEW() => "toggle_view"
    | CMD_ESCAPE() => "escape"
    | CMD_WORD_LEFT() => "word_left"
    | CMD_WORD_RIGHT() => "word_right"
    | CMD_SELECT_WORD_LEFT() => "select_word_left"
    | CMD_SELECT_WORD_RIGHT() => "select_word_right"
    | CMD_DELETE_WORD_LEFT() => "delete_word_left"
    | CMD_DELETE_WORD_RIGHT() => "delete_word_right"
    | CMD_DOC_START() => "doc_start"
    | CMD_DOC_END() => "doc_end"
    | CMD_SELECT_DOC_START() => "select_doc_start"
    | CMD_SELECT_DOC_END() => "select_doc_end"
    | CMD_PAGE_UP() => "page_up"
    | CMD_PAGE_DOWN() => "page_down"
    | CMD_SELECT_PAGE_UP() => "select_page_up"
    | CMD_SELECT_PAGE_DOWN() => "select_page_down"
    | CMD_NEXT_TAB() => "next_tab"
    | CMD_PREV_TAB() => "prev_tab"
    | CMD_NAV_BACK() => "nav_back"
    | CMD_NAV_FORWARD() => "nav_forward"
    | CMD_OPEN_DOC_SEARCH() => "open_doc_search"
    | CMD_KILL_LINE() => "kill_line"
    | CMD_RELOAD_KEYBINDINGS() => "reload_keybindings"
    | CMD_DOC_FONT_INCREASE() => "doc_font_increase"
    | CMD_DOC_FONT_DECREASE() => "doc_font_decrease"
    | CMD_SPLIT_TOGGLE() => "split_toggle"
    | CMD_PARA_UP() => "para_up"
    | CMD_PARA_DOWN() => "para_down"
    | CMD_SELECT_PARA_UP() => "select_para_up"
    | CMD_SELECT_PARA_DOWN() => "select_para_down"

(* The command of code n or below that is named by the bytes [st, en): a command is read by the
   very name it is written with. *)
fun km_cmd_named{lo,hi:nat | lo < hi; hi <= SZ_MAX}{n:nat} .<n>. (
    b: !Buf,
    st: int(lo),
    en: int(hi),
    n: int(n)
): Cmd =
    if n = 0 then
        CMD_NONE
    else let
        val cmd = cmd_of_code(n)
    in
        if km_slice_eq(b, st, en, keymap_cmd_name(cmd)) then
            cmd
        else
            km_cmd_named(b, st, en, n - 1)
    end

(* The range a caller names is parsed once: a range with a negative end, an empty one, or a start
   past the end, names no command. *)
implement keymap_cmd_by_name(b, st, en) = let
    val e = km_nat(en)
in
    if e < 0 then
        CMD_NONE
    else let
        val s = km_start(e, st)
    in
        if s < 0 then
            CMD_NONE
        else if s >= e then
            CMD_NONE
        else
            km_cmd_named(b, s, e, CMD_CODE_LAST)
    end
end
