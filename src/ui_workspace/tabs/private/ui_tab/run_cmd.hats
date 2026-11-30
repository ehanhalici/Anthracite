(* A caret motion or an edit asks the next frame to bring the caret row into view. *)
fun follow_effect{nD1,tD1:nat}(d: !DocOf(nD1, tD1), effect: CaretEffect): void =
    case+ effect of
    | CaretFollows() => doc_request_follow(d)
    | CaretStays() => ()

fun run_cmd(d: &Doc >> Doc, cmd: Cmd): void = let
    val () = run_motion_cmd(d, cmd)
    val () = run_edit_cmd(d, cmd)
in
    follow_effect(d, cmd_caret_effect(cmd))
end

implement tabs_cmd(ts, idx, cmd) = let
    implement tab_at$work<>(doc, path, title, scroll) = run_cmd(doc, cmd)
in
    tabs_at<>(ts, idx)
end

fun run_page{nD1,tD1:nat}(d: !DocOf(nD1, tD1), cmd: Cmd, lines: int): void =
    if is_cmd(cmd, CMD_PAGE_UP) then
        doc_page_up_move(d, lines)
    else if is_cmd(cmd, CMD_PAGE_DOWN) then
        doc_page_down_move(d, lines)
    else if is_cmd(cmd, CMD_SELECT_PAGE_UP) then
        doc_page_up_select(d, lines)
    else if is_cmd(cmd, CMD_SELECT_PAGE_DOWN) then
        doc_page_down_select(d, lines)
    else
        ()

implement tabs_page(ts, idx, cmd, lines) = let
    implement tab_at$work<>(doc, path, title, scroll) =
        (run_page(doc, cmd, lines); follow_effect(doc, cmd_caret_effect(cmd)))
in
    tabs_at<>(ts, idx)
end

implement tabs_ins(ts, idx, p, n) = let
    implement tab_at$work<>(doc, path, title, scroll) =
        if igt(n, 0) then
            (doc_insert(doc, p, n); doc_request_follow(doc))
        else
            ()
in
    tabs_at<>(ts, idx)
end

implement tabs_ins_buf(ts, idx, b, n) = tabs_ins(ts, idx, buf_ptr(b), n)

implement tabs_ins_bytes(ts, idx, b) = tabs_ins(ts, idx, bufn_ptr(b), bufn_len(b))

(* A wheel, pan or scrollbar scroll moves the view away from the caret on purpose: a follow
   still pending from a key in the same batch of events must not snap it back. *)
implement tabs_scroll(ts, idx, dv, lim) = let
    implement tab_at$work<>(doc, path, title, scroll) =
        (
            doc_drop_follow(doc);
            (* clamp: scrolling above the top stops at 0; a limit below 0 (short pane) pins the view at 0 *)
            scroll := imax(0, imin(lim, iadd(scroll, dv)))
        )
in
    tabs_at<>(ts, idx)
end

fun tabs_get_scroll_m{n:nat} .<n>. (ts: !TabList(n), idx: int): int =
    case+ ts of
    | TNil() => 0
    | TCons(_, _, _, sc, rest) =>
        if ieq(idx, 0) then
            sc
        else
            tabs_get_scroll_m(rest, isub(idx, 1))

implement tabs_get_scroll(ts, idx) = checked_nat("tabs_get_scroll", tabs_get_scroll_m(ts, idx))

implement tabs_set_scroll(ts, idx, sc) = let
    implement tab_at$work<>(doc, path, title, scroll) =
        (
            doc_drop_follow(doc);
            (* clamp: a restored scroll above the top is clipped to 0 *)
            scroll := imax(0, sc)
        )
in
    tabs_at<>(ts, idx)
end

implement tabs_set_caret(ts, idx, c) = let
    implement tab_at$work<>(doc, path, title, scroll) = doc_set_caret_move(doc, c)
in
    tabs_at<>(ts, idx)
end

fun tabs_sync_cursor_focus_m{n:nat} .<n>. (
    ts: !TabList(n),
    focused: bool,
    active_idx: int,
    i: int
): void =
    case+ ts of
    | TNil() => ()
    | TCons(doc, _, _, _, rest) => let
            val () = doc_set_cursor_active(doc, focused andalso ieq(i, active_idx))
        in
            tabs_sync_cursor_focus_m(rest, focused, active_idx, iadd(i, 1))
        end

implement tabs_sync_cursor_focus(ts, focused, active_idx) =
    tabs_sync_cursor_focus_m(ts, focused, active_idx, 0)

datatype TabTextField =
      TabFieldPath
    | TabFieldTitle

fun tabs_get_buf_m{n:nat} .<n>. (
    ts: !TabList(n),
    idx: int,
    field: TabTextField,
    dst: &Buf >> _
): void =
    case+ ts of
    | TNil() => buffer_clear(dst)
    | TCons(_, path, title, _, rest) =>
        if ieq(idx, 0) then (
            buffer_clear(dst);
            case+ field of
            | TabFieldPath() => buffer_append_all(dst, path)
            | TabFieldTitle() => buffer_append_all(dst, title)
        ) else
            tabs_get_buf_m(rest, isub(idx, 1), field, dst)

implement tabs_get_path(ts, idx, dst) = tabs_get_buf_m(ts, idx, TabFieldPath(), dst)

implement tabs_get_title(ts, idx, dst) = tabs_get_buf_m(ts, idx, TabFieldTitle(), dst)

fun path_has_prefix(p: !Buf, pfx: !Buf): bool = let
    val plen = buf_len(p)
    val xlen = buf_len(pfx)
in
    if ilt(plen, xlen) orelse ile(xlen, 0) then
        false
    else if ieq(plen, xlen) then
        buf_range_eq(p, 0, pfx, 0, xlen)
    else
        buf_byte_is(p, xlen, CHAR_SLASH) andalso buf_range_eq(p, 0, pfx, 0, xlen)
end

fun append_suffix_opt(np: &Buf >> _, path: !Buf, olen: int, plen: int): void =
    if igt(plen, olen) then
        buffer_append_range(np, path, olen, plen)
    else
        ()

fun rewrite_tab_path(path: &Buf >> _, title: &Buf >> _, old_p: !Buf, new_p: !Buf): void =
    if path_has_prefix(path, old_p) then let
        val plen = buf_len(path)
        val olen = buf_len(old_p)
        var np = buf_make(iadd(buf_len(new_p), isub(plen, olen)))
        val () = buffer_append_all(np, new_p)
        val () = append_suffix_opt(np, path, olen, plen)
        val () = buffer_clear(path)
        val () = buffer_append_all(path, np)
        val () = buf_free(np)
        val () = buffer_clear(title)
    in
        base_name_no_md(path, title)
    end else
        ()

fun tabs_rename_at{n:nat} .<n>. (ts: !TabList(n), old_p: !Buf, new_p: !Buf): void =
    case+ ts of
    | TNil() => ()
    | @TCons(_, path, title, _, rest) => let
            val () = rewrite_tab_path(path, title, old_p, new_p)
            val () = tabs_rename_at(rest, old_p, new_p)
            prval () = fold@(ts)
        in
            ()
        end

implement tabs_rename_prefix(ts, old_p, new_p) = let
    val () = tabs_rename_at(ts, old_p, new_p)
in
    ts
end

fun resolve_save_path(path: Buf, title: !Buf, vault: !Buf, idx: int): Buf =
    if ieq(idx, 0) andalso ieq(buf_len(path), 0) andalso igt(buf_len(vault), 0) then let
        var nb = buf_make(iadd(buf_len(vault), iadd(buf_len(title), 8)))
        val () = child_path(vault, title, nb)
        val need_md = not(ends(nb, ".md"))
        val () = buffer_append_string_if(nb, toggle_of(need_md), ".md")
        val () = buf_free(path)
    in
        nb
    end else
        path

fun resolve_one_path(path: Buf, title: !Buf, vault: !Buf): Buf =
    resolve_save_path(path, title, vault, 0)

(* The flush of one tab (see tabs_flush_plan): an untitled tab without text has nothing to
   keep, so no flush creates a file for it (Ctrl+S names the active one first). *)
fun untitled_blank{nD1,tD1:nat}(path: !Buf, doc: !DocOf(nD1, tD1)): bool =
    ieq(buf_len(path), 0) andalso ieq(doc_text_len(doc), 0)

fun flush_cell{nD1,tD1:nat}(
    doc: !DocOf(nD1, tD1),
    path: &Buf >> _,
    title: !Buf,
    vault: !Buf,
    all: bool
): TabSave =
    if untitled_blank(path, doc) then
        TabSaveNothing(false)
    else let
        val () = path := resolve_one_path(path, title, vault)
    in
        if all then
            save_plan_cell(doc, path)
        else if ile(buf_len(path), 0) then
            TabSaveNothing(false)
        else
            case+ image_by_name(path) of
            | ~Some_vt(image) =>
                if image then
                    TabSaveNothing(true)
                else
                    TabSaveCheck(NeedNoteState(need_path_of(path), false))
            | ~None_vt() => TabSaveCheck(NeedNoteState(need_path_of(path), true))
    end

fun flush_plan_at{n:nat} .<n>. (ts: !TabList(n), idx: int, vault: !Buf, all: bool): TabSave =
    case+ ts of
    | TNil() => TabSaveNothing(false)
    | @TCons(doc, path, title, _, rest) =>
        if ieq(idx, 0) then let
            val r = flush_cell(doc, path, title, vault, all)
            prval () = fold@(ts)
        in
            r
        end else let
            val r = flush_plan_at(rest, isub(idx, 1), vault, all)
            prval () = fold@(ts)
        in
            r
        end

implement tabs_flush_plan(ts, idx, vault, all) = flush_plan_at(ts, idx, vault, all)

(* A note is flushed on exit when its file is missing or it has an unsaved copy. *)
fun flush_checked_cell{nD1,tD1:nat}(
    doc: !DocOf(nD1, tD1),
    path: !Buf,
    all: bool,
    s: NoteState
): TabSave =
    if image_by_state(path, s) then
        TabSaveNothing(true)
    else if all then
        save_write(doc, path)
    else if not(s.exists) orelse s.shadow then
        save_write(doc, path)
    else
        TabSaveNothing(false)

fun flush_checked_at{n:nat} .<n>. (ts: !TabList(n), idx: int, all: bool, s: NoteState): TabSave =
    case+ ts of
    | TNil() => TabSaveNothing(false)
    | TCons(doc, path, _, _, rest) =>
        if ieq(idx, 0) then
            flush_checked_cell(doc, path, all, s)
        else
            flush_checked_at(rest, isub(idx, 1), all, s)

implement tabs_flush_checked(ts, idx, all, a) = flush_checked_at(ts, idx, all, answer_note_state(a))

fun copy_here{nD1,tD1:nat}(doc: !DocOf(nD1, tD1), dst: &Buf >> _): void = let
    val a = doc_anchor(doc)
    val c = doc_caret(doc)
    val lo = imin(a, c)
    val hi = imax(a, c)
    val () = buf_ensure(dst, iadd(isub(hi, lo), 2))
    val cap = buf_cap(dst)
    val n = doc_slice_buf(doc, lo, hi, dst, cap)
    val fitted = buf_set_len_checked(dst, n)
in
    if fitted then
        ()
    else
        println!("event=buf_length status=failed reason=length_outside_capacity")
end

(* Copies the selection of tab idx (nothing past the end). *)
fun tabs_copy_impl{n:nat} .<n>. (ts: !TabList(n), idx: int, dst: &Buf >> _): void =
    case+ ts of
    | TNil() => ()
    | TCons(doc, _, _, _, rest) =>
        if ieq(idx, 0) then
            copy_here(doc, dst)
        else
            tabs_copy_impl(rest, isub(idx, 1), dst)

implement tabs_copy(ts, idx, dst) = tabs_copy_impl(ts, idx, dst)

(* Var olan ama okunamayan dosya acilmaz: bos belge kaydedilip dosya ezilmesin. *)
fun open_loaded(ts: Tabs, doc: Doc, path: Buf): Tabs = let
    var title = buf_make(OPEN_LOADED_TITLE_INITIAL_BYTES)
    val () = base_name_no_md(path, title)
in
    tabs_add(ts, doc, path, title)
end

implement tabs_wrap(ts, idx, pre, plen, suf, suflen) = let
    implement tab_at$work<>(doc, path, title, scroll) =
        (doc_wrap(doc, pre, plen, suf, suflen); doc_request_follow(doc))
in
    tabs_at<>(ts, idx)
end

fun md_digit_prefix_m{nD1,tD1:nat}{rem:nat} .<rem>. (
    d: !DocOf(nD1, tD1),
    i: int,
    n: int,
    cnt: int,
    rem: int(rem)
): int =
    if rem = 0 then
        0
    else if ige(i, n) orelse igt(cnt, 5) then
        0
    else (
        case+ text_ix(doc_text_len(d), i) of
        | @{found = false, at = _} => 0
        | @{found = true, at = p} => let
                val c = doc_byte_at(d, p)
            in
                if ige(c, 48) andalso ile(c, 57) then
                    md_digit_prefix_m(d, iadd(i, 1), n, iadd(cnt, 1), rem - 1)
                else if igt(cnt, 0)
                    andalso ieq(c, 46)
                    andalso ilt(iadd(i, 1), n)
                    andalso byte_is(d, iadd(i, 1), 32)
                then
                    iadd(cnt, 2)
                else
                    0
            end
    )

fun md_hash_prefix_m{nD1,tD1:nat}{rem:nat} .<rem>. (
    d: !DocOf(nD1, tD1),
    i: int,
    n: int,
    cnt: int,
    rem: int(rem)
): int =
    if rem = 0 then
        0
    else if ige(i, n) orelse igt(cnt, 6) then
        0
    else (
        case+ text_ix(doc_text_len(d), i) of
        | @{found = false, at = _} => 0
        | @{found = true, at = p} => let
                val c = doc_byte_at(d, p)
            in
                if ieq(c, 35) then
                    md_hash_prefix_m(d, iadd(i, 1), n, iadd(cnt, 1), rem - 1)
                else if igt(cnt, 0) andalso ieq(c, 32) then
                    iadd(cnt, 1)
                else
                    0
            end
    )

fun md_line_prefix_len{nD1,tD1:nat}(d: !DocOf(nD1, tD1), ls: int, n: int): int =
    if ilt(ls, 0) orelse ige(ls, n) then
        0
    else (
        case+ text_ix(doc_text_len(d), ls) of
        | @{found = false, at = _} => 0
        | @{found = true, at = p0} => let
                val b0 = doc_byte_at(d, p0)
            in
                if ieq(b0, 35) then
                    md_hash_prefix_m(d, ls, n, 0, 8)
                else if ieq(b0, 45)
                    andalso ilt(iadd(ls, 5), n)
                    andalso byte_is(d, iadd(ls, 1), 32)
                    andalso byte_is(d, iadd(ls, 2), 91)
                    andalso byte_is(d, iadd(ls, 4), 93)
                    andalso byte_is(d, iadd(ls, 5), 32)
                then
                    6
                else if (ieq(b0, 45) orelse ieq(b0, 42) orelse ieq(b0, 62))
                    andalso ilt(iadd(ls, 1), n)
                    andalso byte_is(d, iadd(ls, 1), 32)
                then
                    2
                else if ige(b0, 48) andalso ile(b0, 57) then
                    md_digit_prefix_m(d, ls, n, 0, 8)
                else
                    0
            end
    )

fun doc_apply_line_prefix(d: &Doc >> Doc, pre: string, plen: int): void = let
    val c = doc_caret(d)
    val line = doc_line_of(d, c)
    val ls = doc_line_start(d, line)
    val n = doc_text_len(d)
    val old_len = md_line_prefix_len(d, ls, n)
    val () = doc_set_caret_move(d, ls)
    val () =
        if igt(old_len, 0) then
            doc_delete_range(d, ls, imin(n, iadd(ls, old_len)))
        else
            ()
    val () =
        if igt(plen, 0) then
            doc_insert(d, c_str_ptr(pre), plen)
        else
            ()
    val after =
        if ige(c, iadd(ls, old_len)) then
            iadd(ls, iadd(plen, isub(c, iadd(ls, old_len))))
        else
            iadd(ls, plen)
    val dl = doc_text_len(d)
in
    doc_set_caret_move(d, imin(dl, after))
end

implement tabs_set_line_prefix(ts, idx, pre, plen) = let
    implement tab_at$work<>(doc, path, title, scroll) =
        if ilt(plen, 0) then
            println!("event=tab_line_prefix status=rejected reason=negative_length plen=", plen)
        else (
            doc_apply_line_prefix(doc, pre, plen);
            doc_request_follow(doc)
        )
in
    tabs_at<>(ts, idx)
end

fun tab_path_matches_target(path: !Buf, target: !Buf, is_dir: bool): bool = let
    val plen = buf_len(path)
    val tlen = buf_len(target)
in
    if ile(tlen, 0) orelse ilt(plen, tlen) then
        false
    else if ieq(plen, tlen) then
        buffer_equal_from(path, target, 0)
    else if not(is_dir) then
        false
    else
        buf_byte_is(path, tlen, 47) andalso buf_range_eq(path, 0, target, 0, tlen)
end

(* In place: matching cells are unlinked and freed, the others kept. *)
fun tabs_discard_at{n:nat} .<n>. (
    ts: &TabList(n) >> [m:nat] TabList(m),
    target: !Buf,
    is_dir: bool
): void =
    case+ ts of
    | TNil() => ()
    | @TCons(doc, path, title, sc, rest) =>
        if tab_path_matches_target(path, target, is_dir) then let
            prval () = fold@(ts)
        in
            case+ ts of
            | ~TCons(doc2, path2, title2, _, tail) => let
                    val () = doc_free(doc2)
                    val () = buf_free(path2)
                    val () = buf_free(title2)
                    val () = ts := tail
                in
                    tabs_discard_at(ts, target, is_dir)
                end
            | ~TNil() => ts := TNil()
        end else let
            val () = tabs_discard_at(rest, target, is_dir)
            prval () = fold@(ts)
        in
            ()
        end

implement tabs_discard_matching(ts, target, is_dir) = let
    var cells = ts
    val () = tabs_discard_at(cells, target, is_dir)
in
    cells
end
