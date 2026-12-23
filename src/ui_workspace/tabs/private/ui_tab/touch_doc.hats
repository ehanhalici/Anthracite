fun tabs_free_walk{n:nat} .<n>. (ts: TabList(n), left: &PendingWork >> _):<1> void =
    case+ ts of
    | ~TNil() => ()
    | ~TCons(doc, path, title, _, rest) => let
            val () = pending_work_join(left, doc_free(doc))
            val () = buf_free(path)
            val () = buf_free(title)
        in
            tabs_free_walk(rest, left)
        end

implement tabs_free(ts) = let
    var left: PendingWork = pending_work_none()
    val () = tabs_free_walk(ts, left)
in
    left
end

(* The save of one tab: nothing for an untitled tab or an image (an image tab holds no
   text: writing it would destroy the image), else the physical write of its text. *)
fn save_write{nD1,tD1:nat}(doc: !DocOf(nD1, tD1), path: !Buf):<1> TabSave =
    TabSaveWrite(doc_save_need(doc, buffer_c_string(path), WriteNotePhysical()))

fn save_plan_cell{nD1,tD1:nat}(doc: !DocOf(nD1, tD1), path: !Buf):<1> TabSave =
    case+ image_by_name(path) of
    | ~Some_vt(image) =>
        if image then
            TabSaveNothing(true)
        else if buf_len(path) <= 0 then
            TabSaveNothing(false)
        else
            save_write(doc, path)
    | ~None_vt() => TabSaveCheck(NeedNoteState(need_path_of(path), true))

implement tabs_save_plan(ts, idx) = let
    implement tab_get$work<TabSave> (doc, path, title, scroll) = save_plan_cell(doc, path)

    implement tab_get$none<TabSave> () = TabSaveNothing(false)
in
    tabs_get<TabSave>(ts, idx)
end

implement tabs_save_checked(ts, idx, a) = let
    val s = answer_note_state(a)

    implement tab_get$work<TabSave> (doc, path, title, scroll) =
        if image_by_state(path, s) then
            TabSaveNothing(true)
        else
            save_write(doc, path)

    implement tab_get$none<TabSave> () = TabSaveNothing(false)
in
    tabs_get<TabSave>(ts, idx)
end

fn drop_head{n:nat}(
    doc: Doc,
    path: Buf,
    title: Buf,
    rest: TabList(n),
    left: &PendingWork >> _
):<1> TabList(n) = let
    val () = pending_work_join(left, doc_free(doc))
    val () = buf_free(path)
    val () = buf_free(title)
in
    rest
end

(* In place: the cell at i is replaced by the rest. *)
fun tabs_drop_at{n,i:nat} .<n>. (
    ts: &TabList(n) >> [m:nat | m <= n] TabList(m),
    i: int(i),
    left: &PendingWork >> _
):<1> void =
    case+ ts of
    | TNil() => ()
    | @TCons(_, _, _, _, rest) =>
        if i = 0 then let
            prval () = fold@(ts)
        in
            case+ ts of
            | ~TCons(doc, path, title, _, tail) => ts := drop_head(doc, path, title, tail, left)
            | ~TNil() => ts := TNil()
        end else let
            val () = tabs_drop_at(rest, i - 1, left)
            prval () = fold@(ts)
        in
            ()
        end

(* Kayit basarisiz olursa sekme korunur: veri kaybi olmaz. *)
implement tabs_drop_saved(ts, i, saved, left) =
    case+ saved of
    | Off() => ts
    | On() => let
            var cells = ts
            val () = tabs_drop_at(cells, i, left)
        in
            cells
        end

fun tabs_append_at{n:nat | n < TABS_MAX} .<n>. (
    ts: &TabList(n) >> TabList(n + 1),
    doc: Doc,
    path: Buf,
    title: Buf,
    sc: DocY
):<!wrt> void =
    case+ ts of
    | ~TNil() => ts := TCons(doc, path, title, sc, TNil())
    | @TCons(_, _, _, _, rest) => let
            val () = tabs_append_at(rest, doc, path, title, sc)
            prval () = fold@(ts)
        in
            ()
        end

fn tabs_append_impl{n:nat}(ts: TabList(n), doc: Doc, path: Buf, title: Buf, sc: DocY):<1> TabsPut =
    if tabs_len(ts) < TABS_MAX then let
        var cells = ts
        val () = tabs_append_at(cells, doc, path, title, sc)
    in
        TabsPutDone(cells)
    end else
        tabs_full_drop(ts, doc, path, title)

implement tabs_append(ts, doc, path, title, sc) = tabs_append_impl(ts, doc, path, title, sc)

implement tabs_add(ts, doc, path, title) = tabs_append_impl(ts, doc, path, title, 0LL)

(* Tab idx gets the new document (scroll 0); doc and path become those it held. *)
fun tabs_replace_at{n,i:nat | i < n} .<n>. (
    ts: &TabList(n) >> TabList(n),
    idx: int(i),
    doc: &Doc >> _,
    path: &Buf >> _,
    title: Buf
):<1> void =
    case+ ts of
    | @TCons(d, p, t, sc, rest) =>
        if idx = 0 then let
            val old_doc = d
            val () = d := doc
            val () = doc := old_doc
            val old_path = p
            val () = p := path
            val () = path := old_path
            val () = buf_free(t)
            val () = t := title
            val () = sc := 0LL
            prval () = fold@(ts)
        in
            ()
        end else let
            val () = tabs_replace_at(rest, idx - 1, doc, path, title)
            prval () = fold@(ts)
        in
            ()
        end

(* Past the end (or before the start) the document is appended. *)
implement tabs_replace(ts, idx, doc, path, title) =
    if idx < 0 then
        tabs_add(ts, doc, path, title)
    else if idx < tabs_len(ts) then let
        var cells = ts
        var held = doc
        var held_path = path
        val () = tabs_replace_at(cells, idx, held, held_path, title)
    in
        TabsPutReplaced(cells, held, held_path)
    end else
        tabs_add(ts, doc, path, title)

macdef PAGE_STEP_LINES = 15
macdef INDENT_TEXT = "  "
macdef BOLD_MARK = "**"
macdef ITALIC_MARK = "*"
macdef WIKILINK_OPEN = "[["
macdef WIKILINK_CLOSE = "]]"

fn select_all{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!ntm,!wrt> void = let
    val () = doc_set_caret_move(d, 0)
in
    doc_set_caret_extend(d, doc_text_len(d))
end

fn delete_selection(d: &Doc >> Doc):<1> void =
    if doc_caret(d) <> doc_anchor(d) then
        doc_delete(d)
    else
        ()

(* A mark too long to be a size (os/cstr.sats) wraps nothing. *)
fn wrap_selection(d: &Doc >> Doc, open_mark: string, close_mark: string):<1> void =
    case+ strlen_of(open_mark) of
    | ~StrlenFits(o) => (
            case+ strlen_of(close_mark) of
            | ~StrlenFits(c) => doc_wrap(d, open_mark, o, close_mark, c)
            | ~StrlenTooLong() => ()
        )
    | ~StrlenTooLong() => ()

(* Whether the text holds the byte v at p (false when p is not in the text). *)
fn byte_is{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: TabIx, v: natLt(256)):<1> bool =
    case+ text_ix(doc_text_len(d), p) of
    | @{found = false, at = _} => false
    | @{found = true, at = q} => doc_byte_at(d, q) = v

(* The motions over the note's lines. *)
fn run_line_motion_cmd{nD1,tD1:nat}(d: !DocOf(nD1, tD1), cmd: Cmd):<1> void =
    if is_cmd(cmd, CMD_CARET_UP) then
        doc_up_move(d)
    else if is_cmd(cmd, CMD_CARET_DOWN) then
        doc_down_move(d)
    else if is_cmd(cmd, CMD_CARET_LINE_START) then
        doc_home_move(d)
    else if is_cmd(cmd, CMD_CARET_LINE_END) then
        doc_end_move(d)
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

fn run_line_select_cmd{nD1,tD1:nat}(d: !DocOf(nD1, tD1), cmd: Cmd):<1> void =
    if is_cmd(cmd, CMD_SELECT_ALL) then
        select_all(d)
    else if is_cmd(cmd, CMD_COLLAPSE_SELECTION) then
        doc_set_caret_move(d, doc_caret(d))
    else if is_cmd(cmd, CMD_SELECT_UP) then
        doc_up_select(d)
    else if is_cmd(cmd, CMD_SELECT_DOWN) then
        doc_down_select(d)
    else if is_cmd(cmd, CMD_SELECT_LINE_START) then
        doc_home_select(d)
    else if is_cmd(cmd, CMD_SELECT_LINE_END) then
        doc_end_select(d)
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

fn run_motion_cmd{nD1,tD1:nat}(d: !DocOf(nD1, tD1), cmd: Cmd):<1> void =
    case+ cmd_caret_motion(cmd) of
    | ~Some_vt(motion) =>
        doc_caret_step(d, @{step = doc_step_on_screen(d, motion.step), reach = motion.reach})
    | ~None_vt() => let
            val () = run_line_motion_cmd(d, cmd)
        in
            run_line_select_cmd(d, cmd)
        end

fn doc_kill_line(d: &Doc >> Doc):<1> void = let
    val c = doc_caret(d)
    val line = doc_line_of(d, c)
    val n = doc_nlines(d)
    val line_end = (
        if line < n - 1 then
            doc_line_start(d, line + 1)
        else
            doc_text_len(d)
    ): DocPos
    val text_end = (
        if line_end > c then (
            if byte_is(d, line_end - 1, CHAR_LF) then
                line_end - 1
            else
                line_end
        ) else
            line_end
    ): DocPos
    val stop = (if text_end > c then text_end else line_end): DocPos
in
    if stop > c then
        doc_delete_range(d, c, stop)
    else
        ()
end

(* Cut deletes the selection like delete selection; its caller has copied it first (the
   context menu's exec_cut, BUG-048). *)
fn run_note_edit_cmd(d: &Doc >> Doc, cmd: Cmd):<1> void =
    if is_cmd(cmd, CMD_DELETE_SELECTION) orelse is_cmd(cmd, CMD_CUT) then
        delete_selection(d)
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
    else if is_cmd(cmd, CMD_INDENT) then (
        case+ strlen_of(INDENT_TEXT) of
        | ~StrlenFits(n) => doc_insert(d, c_str_ptr(INDENT_TEXT), n)
        | ~StrlenTooLong() => ()
    ) else
        ()

fn run_edit_cmd(d: &Doc >> Doc, cmd: Cmd):<1> void =
    case+ cmd_caret_cut(cmd) of
    | ~Some_vt(step) => doc_cut_step(d, step)
    | ~None_vt() => run_note_edit_cmd(d, cmd)
