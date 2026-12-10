implement touch_doc(d) = doc_touch(d)

fun tabs_free_walk{n:nat} .<n>. (ts: TabList(n)): void =
    case+ ts of
    | ~TNil() => ()
    | ~TCons(doc, path, title, sc, rest) => let
            val () = doc_free(doc)
            val () = buf_free(path)
            val () = buf_free(title)
            val () = seen_int(sc) (* a scroll offset owns nothing to release *)
        in
            tabs_free_walk(rest)
        end

implement tabs_free(ts) = tabs_free_walk(ts)

(* The save of one tab: nothing for an untitled tab or an image (an image tab holds no
   text: writing it would destroy the image), else the physical write of its text. *)
fun save_write{nD1,tD1:nat}(doc: !DocOf(nD1, tD1), path: !Buf): TabSave =
    TabSaveWrite(doc_save_need(doc, buffer_c_string(path), WriteNotePhysical()))

fun save_plan_cell{nD1,tD1:nat}(doc: !DocOf(nD1, tD1), path: !Buf): TabSave =
    case+ image_by_name(path) of
    | ~Some_vt(image) =>
        if image then
            TabSaveNothing(true)
        else if ile(buf_len(path), 0) then
            TabSaveNothing(false)
        else
            save_write(doc, path)
    | ~None_vt() => TabSaveCheck(NeedNoteState(need_path_of(path), true))

fun save_plan_at{n,i:nat} .<n>. (ts: !TabList(n), idx: int(i)): TabSave =
    case+ ts of
    | TNil() => TabSaveNothing(false)
    | TCons(doc, path, _, _, rest) =>
        if idx = 0 then
            save_plan_cell(doc, path)
        else
            save_plan_at(rest, idx - 1)

implement tabs_save_plan(ts, idx) = let
    val i = tab_ix(idx)
in
    if i >= 0 then
        save_plan_at(ts, i)
    else
        TabSaveNothing(false)
end

fun save_checked_at{n,i:nat} .<n>. (ts: !TabList(n), idx: int(i), s: NoteState): TabSave =
    case+ ts of
    | TNil() => TabSaveNothing(false)
    | TCons(doc, path, _, _, rest) =>
        if idx = 0 then (
            if image_by_state(path, s) then
                TabSaveNothing(true)
            else
                save_write(doc, path)
        ) else
            save_checked_at(rest, idx - 1, s)

implement tabs_save_checked(ts, idx, a) = let
    val s = answer_note_state(a)
    val i = tab_ix(idx)
in
    if i >= 0 then
        save_checked_at(ts, i, s)
    else
        TabSaveNothing(false)
end

fun report_save_at{n,i:nat} .<n>. (ts: !TabList(n), idx: int(i)): void =
    case+ ts of
    | TNil() => ()
    | TCons(doc, path, _, _, rest) =>
        if idx = 0 then
            report_failure("doc_save", buffer_c_string(path))
        else
            report_save_at(rest, idx - 1)

implement tabs_save_done(ts, idx, a) = let
    val ok = answer_written(a)
in
    if ok then
        true
    else let
        val i = tab_ix(idx)
        val () = if i >= 0 then report_save_at(ts, i) else ()
    in
        false
    end
end

fun drop_head(doc: Doc, path: Buf, title: Buf, sc: int, rest: Tabs): Tabs = let
    val () = doc_free(doc)
    val () = buf_free(path)
    val () = buf_free(title)
    val () = seen_int(sc) (* the closed tab's scroll offset is dropped with it *)
in
    rest
end

(* In place: the cell at i is replaced by the rest. *)
fun tabs_drop_at{n,i:nat} .<n>. (ts: &TabList(n) >> [m:nat] TabList(m), i: int(i)): void =
    case+ ts of
    | TNil() => ()
    | @TCons(_, _, _, _, rest) =>
        if i = 0 then let
            prval () = fold@(ts)
        in
            case+ ts of
            | ~TCons(doc, path, title, sc, tail) => ts := drop_head(doc, path, title, sc, tail)
            | ~TNil() => ts := TNil()
        end else let
            val () = tabs_drop_at(rest, i - 1)
            prval () = fold@(ts)
        in
            ()
        end

(* A negative index names no tab: it is rejected visibly and nothing is dropped. Kayit
   basarisiz olursa sekme korunur: veri kaybi olmaz. *)
implement tabs_drop_saved(ts, i, saved) = let
    val k = tab_ix(i)
in
    if k < 0 then let
        val () = println!("event=tabs_drop status=rejected reason=negative_index index=", i)
    in
        ts
    end else (
        case+ saved of
        | Off() => ts
        | On() => let
                var cells = ts
                val () = tabs_drop_at(cells, k)
            in
                cells
            end
    )
end

fun tabs_append_at{n:nat} .<n>. (
    ts: &TabList(n) >> TabList(n + 1),
    doc: Doc,
    path: Buf,
    title: Buf,
    sc: int
): void =
    case+ ts of
    | ~TNil() => ts := TCons(doc, path, title, sc, TNil())
    | @TCons(_, _, _, _, rest) => let
            val () = tabs_append_at(rest, doc, path, title, sc)
            prval () = fold@(ts)
        in
            ()
        end

fun tabs_append_impl(ts: Tabs, doc: Doc, path: Buf, title: Buf, sc: int): Tabs = let
    var cells = ts
    val () = tabs_append_at(cells, doc, path, title, sc)
in
    cells
end

implement tabs_append(ts, doc, path, title, sc) = tabs_append_impl(ts, doc, path, title, sc)

implement tabs_add(ts, doc, path, title) = tabs_append_impl(ts, doc, path, title, 0)

(* Tab idx gets the new document (scroll 0); past the end it is appended. *)
fun tabs_replace_at{n,i:nat} .<n>. (
    ts: &TabList(n) >> [m:nat] TabList(m),
    idx: int(i),
    doc: Doc,
    path: Buf,
    title: Buf
): void =
    case+ ts of
    | ~TNil() => ts := TCons(doc, path, title, 0, TNil())
    | @TCons(d, p, t, sc, rest) =>
        if idx = 0 then let
            val () = doc_free(d)
            val () = buf_free(p)
            val () = buf_free(t)
            val () = d := doc
            val () = p := path
            val () = t := title
            val () = sc := 0
            prval () = fold@(ts)
        in
            ()
        end else let
            val () = tabs_replace_at(rest, idx - 1, doc, path, title)
            prval () = fold@(ts)
        in
            ()
        end

implement tabs_replace(ts, idx, doc, path, title) = let
    val i = tab_ix(idx)
in
    if i >= 0 then let
        var cells = ts
        val () = tabs_replace_at(cells, i, doc, path, title)
    in
        cells
    end else
        tabs_add(ts, doc, path, title)
end

macdef PAGE_STEP_LINES = 15
macdef INDENT_TEXT = "  "
macdef BOLD_MARK = "**"
macdef ITALIC_MARK = "*"
macdef WIKILINK_OPEN = "[["
macdef WIKILINK_CLOSE = "]]"

fun select_all{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): void = let
    val () = doc_set_caret_move(d, 0)
in
    doc_set_caret_extend(d, doc_text_len(d))
end

fun delete_selection(d: &Doc >> Doc): void =
    if ine(doc_caret(d), doc_anchor(d)) then
        doc_delete(d)
    else
        ()

fun wrap_selection(d: &Doc >> Doc, open_mark: string, close_mark: string): void =
    doc_wrap(d, open_mark, c_strlen(open_mark), close_mark, c_strlen(close_mark))

fun is_ar_byte(b: int): bool = b >= 216 andalso b <= 219

(* Whether the text holds the byte v at p (false when p is not in the text). *)
fun byte_is{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, v: int): bool =
    case+ text_ix(doc_text_len(d), p) of
    | @{found = false, at = _} => false
    | @{found = true, at = q} => ieq(doc_byte_at(d, q), v)

(* Whether the text holds an Arabic lead byte at p (false when p is not in the text). *)
fun ar_byte_at{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int): bool =
    case+ text_ix(doc_text_len(d), p) of
    | @{found = false, at = _} => false
    | @{found = true, at = q} => is_ar_byte(doc_byte_at(d, q))

fun doc_caret_is_ar{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): bool = let
    val c = doc_caret(d)
    val cx = tab_ix(c)
    val len = doc_text_len(d)
in
    if len <= 0 then
        false
    else let
        val b0 = if c < len then ar_byte_at(d, c) else false
        val b1 = if cx > 0 then ar_byte_at(d, cx - 1) else false
        val b2 = if cx > 1 then ar_byte_at(d, cx - 2) else false
    in
        b0 orelse b1 orelse b2
    end
end

fun caret_move_left{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): void =
    if doc_caret_is_ar(d) then
        doc_right_move(d)
    else
        doc_left_move(d)

fun caret_move_right{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): void =
    if doc_caret_is_ar(d) then
        doc_left_move(d)
    else
        doc_right_move(d)

fun caret_select_left{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): void =
    if doc_caret_is_ar(d) then
        doc_right_select(d)
    else
        doc_left_select(d)

fun caret_select_right{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): void =
    if doc_caret_is_ar(d) then
        doc_left_select(d)
    else
        doc_right_select(d)

fun run_caret_motion_cmd{nD1,tD1:nat}(d: !DocOf(nD1, tD1), cmd: Cmd): void =
    if is_cmd(cmd, CMD_CARET_LEFT) then
        caret_move_left(d)
    else if is_cmd(cmd, CMD_CARET_RIGHT) then
        caret_move_right(d)
    else if is_cmd(cmd, CMD_CARET_UP) then
        doc_up_move(d)
    else if is_cmd(cmd, CMD_CARET_DOWN) then
        doc_down_move(d)
    else if is_cmd(cmd, CMD_CARET_LINE_START) then
        doc_home_move(d)
    else if is_cmd(cmd, CMD_CARET_LINE_END) then
        doc_end_move(d)
    else if is_cmd(cmd, CMD_WORD_LEFT) then
        doc_word_left_move(d)
    else if is_cmd(cmd, CMD_WORD_RIGHT) then
        doc_word_right_move(d)
    else if is_cmd(cmd, CMD_DOC_START) then
        doc_doc_start_move(d)
    else if is_cmd(cmd, CMD_DOC_END) then
        doc_doc_end_move(d)
    else if is_cmd(cmd, CMD_PAGE_UP) then
        doc_page_up_move(d, PAGE_STEP_LINES)
    else if is_cmd(cmd, CMD_PAGE_DOWN) then
        doc_page_down_move(d, PAGE_STEP_LINES)
    else if is_cmd(cmd, CMD_PARA_UP) then
        doc_para_up_move(d)
    else if is_cmd(cmd, CMD_PARA_DOWN) then
        doc_para_down_move(d)
    else
        ()

fun run_select_motion_cmd{nD1,tD1:nat}(d: !DocOf(nD1, tD1), cmd: Cmd): void =
    if is_cmd(cmd, CMD_SELECT_ALL) then
        select_all(d)
    else if is_cmd(cmd, CMD_COLLAPSE_SELECTION) then
        doc_set_caret_move(d, doc_caret(d))
    else if is_cmd(cmd, CMD_SELECT_LEFT) then
        caret_select_left(d)
    else if is_cmd(cmd, CMD_SELECT_RIGHT) then
        caret_select_right(d)
    else if is_cmd(cmd, CMD_SELECT_UP) then
        doc_up_select(d)
    else if is_cmd(cmd, CMD_SELECT_DOWN) then
        doc_down_select(d)
    else if is_cmd(cmd, CMD_SELECT_LINE_START) then
        doc_home_select(d)
    else if is_cmd(cmd, CMD_SELECT_LINE_END) then
        doc_end_select(d)
    else if is_cmd(cmd, CMD_SELECT_WORD_LEFT) then
        doc_word_left_select(d)
    else if is_cmd(cmd, CMD_SELECT_WORD_RIGHT) then
        doc_word_right_select(d)
    else if is_cmd(cmd, CMD_SELECT_DOC_START) then
        doc_doc_start_select(d)
    else if is_cmd(cmd, CMD_SELECT_DOC_END) then
        doc_doc_end_select(d)
    else if is_cmd(cmd, CMD_SELECT_PAGE_UP) then
        doc_page_up_select(d, PAGE_STEP_LINES)
    else if is_cmd(cmd, CMD_SELECT_PAGE_DOWN) then
        doc_page_down_select(d, PAGE_STEP_LINES)
    else if is_cmd(cmd, CMD_SELECT_PARA_UP) then
        doc_para_up_select(d)
    else if is_cmd(cmd, CMD_SELECT_PARA_DOWN) then
        doc_para_down_select(d)
    else
        ()

fun run_motion_cmd{nD1,tD1:nat}(d: !DocOf(nD1, tD1), cmd: Cmd): void = let
    val () = run_caret_motion_cmd(d, cmd)
in
    run_select_motion_cmd(d, cmd)
end

fun doc_kill_line(d: &Doc >> Doc): void = let
    val c = doc_caret(d)
    val line = doc_line_of(d, c)
    val n = doc_nlines(d)
    val line_end = (
        if line < n - 1 then
            doc_line_start(d, line + 1)
        else
            doc_text_len(d)
    ): [s:nat] int(s)
    val text_end =
        if igt(line_end, c) andalso byte_is(d, line_end - 1, CHAR_LF) then
            line_end - 1
        else
            line_end
    val stop = if igt(text_end, c) then text_end else line_end
in
    if igt(stop, c) then
        doc_delete_range(d, c, stop)
    else
        ()
end

(* Cut deletes the selection like delete selection; its caller has copied it first (the
   context menu's exec_cut, BUG-048). *)
fun run_edit_cmd(d: &Doc >> Doc, cmd: Cmd): void =
    if is_cmd(cmd, CMD_BACKSPACE) then
        doc_backspace(d)
    else if is_cmd(cmd, CMD_DELETE) then
        doc_delete(d)
    else if is_cmd(cmd, CMD_DELETE_SELECTION) orelse is_cmd(cmd, CMD_CUT) then
        delete_selection(d)
    else if is_cmd(cmd, CMD_DELETE_WORD_LEFT) then
        doc_del_word_left(d)
    else if is_cmd(cmd, CMD_DELETE_WORD_RIGHT) then
        doc_del_word_right(d)
    else if is_cmd(cmd, CMD_KILL_LINE) then
        doc_kill_line(d)
    else if is_cmd(cmd, CMD_UNDO) then
        doc_undo(d)
    else if is_cmd(cmd, CMD_REDO) then
        doc_redo(d)
    else if is_cmd(cmd, CMD_WRAP_BOLD) then
        wrap_selection(d, BOLD_MARK, BOLD_MARK)
    else if is_cmd(cmd, CMD_WRAP_ITALIC) then
        wrap_selection(d, ITALIC_MARK, ITALIC_MARK)
    else if is_cmd(cmd, CMD_WRAP_WIKILINK) then
        wrap_selection(d, WIKILINK_OPEN, WIKILINK_CLOSE)
    else if is_cmd(cmd, CMD_INDENT) then
        doc_insert(d, c_str_ptr(INDENT_TEXT), c_strlen(INDENT_TEXT))
    else
        ()
