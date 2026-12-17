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

(* clamp: scrolling above the top stops at 0, past the limit at the limit *)
fun tab_scroll_within{v:int}(v: llint(v), lim: DocY): DocY =
    if v <= 0LL then
        0LL
    else if v < lim then
        v
    else
        lim

(* A wheel, pan or scrollbar scroll moves the view away from the caret on purpose: a follow
   still pending from a key in the same batch of events must not snap it back. *)
implement tabs_scroll(ts, idx, dv, lim) = let
    implement tab_at$work<>(doc, path, title, scroll) =
        (doc_drop_follow(doc); scroll := tab_scroll_within(scroll + llint_of_any_int(dv), lim))
in
    tabs_at<>(ts, idx)
end

implement tabs_get_scroll(ts, idx) = let
    implement tab_get$work<DocY> (doc, path, title, scroll) = scroll

    implement tab_get$none<DocY> () = 0LL
in
    tabs_get<DocY>(ts, idx)
end

implement tabs_set_scroll(ts, idx, sc) = let
    implement tab_at$work<>(doc, path, title, scroll) =
        (
            doc_drop_follow(doc);
            (* clamp: a restored scroll above the top is clipped to 0 *)
            scroll := ((if sc > 0LL then sc else 0LL): DocY)
        )
in
    tabs_at<>(ts, idx)
end

implement tabs_set_caret(ts, idx, c) = let
    implement tab_at$work<>(doc, path, title, scroll) = doc_set_caret_move(doc, c)
in
    tabs_at<>(ts, idx)
end

(* until: the tabs still to pass before the active one (0: this is it, ~1: it is behind us or
   there is none). *)
fun tabs_sync_cursor_focus_m{n:nat}{u:int | ~1 <= u} .<n>. (
    ts: !TabList(n),
    focused: bool,
    until: int(u)
): void =
    case+ ts of
    | TNil() => ()
    | TCons(doc, _, _, _, rest) => let
            val () = doc_set_cursor_active(doc, focused andalso until = 0)
        in
            if until >= 0 then
                tabs_sync_cursor_focus_m(rest, focused, until - 1)
            else
                tabs_sync_cursor_focus_m(rest, focused, until)
        end

implement tabs_sync_cursor_focus(ts, focused, active_idx) =
    tabs_sync_cursor_focus_m(ts, focused, tab_ix(active_idx))

datatype TabTextField =
      TabFieldPath
    | TabFieldTitle

fun tabs_get_buf_m{n,i:nat} .<n>. (
    ts: !TabList(n),
    idx: int(i),
    field: TabTextField,
    dst: &Buf >> _
): void =
    case+ ts of
    | TNil() => buffer_clear(dst)
    | TCons(_, path, title, _, rest) =>
        if idx = 0 then (
            buffer_clear(dst);
            case+ field of
            | TabFieldPath() => buffer_append_all(dst, path)
            | TabFieldTitle() => buffer_append_all(dst, title)
        ) else
            tabs_get_buf_m(rest, idx - 1, field, dst)

(* A negative idx names no tab: dst is cleared. *)
fun tabs_get_buf(ts: !Tabs, idx: int, field: TabTextField, dst: &Buf >> _): void = let
    val i = tab_ix(idx)
in
    if i >= 0 then
        tabs_get_buf_m(ts, i, field, dst)
    else
        buffer_clear(dst)
end

implement tabs_get_path(ts, idx, dst) = tabs_get_buf(ts, idx, TabFieldPath(), dst)

implement tabs_get_title(ts, idx, dst) = tabs_get_buf(ts, idx, TabFieldTitle(), dst)

implement tab_path_tail(p, pfx) = let
    val plen = buf_len(p)
    val xlen = buf_len(pfx)
in
    if plen < xlen then
        ~1
    else if xlen <= 0 then
        ~1
    else if plen = xlen then
        (if buf_range_eq(p, 0, pfx, 0, xlen) then 0 else ~1)
    else if buf_byte_is(p, xlen, CHAR_SLASH) andalso buf_range_eq(p, 0, pfx, 0, xlen) then
        plen - xlen
    else
        ~1
end

implement tab_path_moved(p, tail, old_p, new_p) = let
    val plen = buf_len(p)
    val olen = buf_len(old_p)
    var moved: Buf = buf_make(imax(4, buf_len(new_p) + tail))
    val () = buffer_append_all(moved, new_p)
    val () =
        if igt(plen, olen) then
            buffer_append_range(moved, p, olen, plen)
        else
            ()
in
    moved
end

fun rewrite_tab_path(path: &Buf >> _, title: &Buf >> _, old_p: !Buf, new_p: !Buf): void = let
    val tail = tab_path_tail(path, old_p)
in
    if tail >= 0 then let
        val np = tab_path_moved(path, tail, old_p, new_p)
        val () = buffer_clear(path)
        val () = buffer_append_all(path, np)
        val () = buf_free(np)
        val () = buffer_clear(title)
    in
        base_name_no_md(path, title)
    end else
        ()
end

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
        var nb = buf_make(iadd(buf_len(vault) + buf_len(title), 8))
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

datatype FlushScope =
    | FlushAll
    | FlushDirty

fun flush_dirty_plan(path: !Buf): TabSave =
    if ile(buf_len(path), 0) then
        TabSaveNothing(false)
    else
        case+ image_by_name(path) of
        | ~Some_vt(image) =>
            if image then
                TabSaveNothing(true)
            else
                TabSaveCheck(NeedNoteState(need_path_of(path), false))
        | ~None_vt() => TabSaveCheck(NeedNoteState(need_path_of(path), true))

fun flush_cell{nD1,tD1:nat}(
    doc: !DocOf(nD1, tD1),
    path: &Buf >> _,
    title: !Buf,
    vault: !Buf,
    scope: FlushScope
): TabSave =
    if untitled_blank(path, doc) then
        TabSaveNothing(false)
    else let
        val () = path := resolve_one_path(path, title, vault)
    in
        case+ scope of
        | FlushAll() => save_plan_cell(doc, path)
        | FlushDirty() => flush_dirty_plan(path)
    end

fun flush_plan_at{n,i:nat} .<n>. (
    ts: !TabList(n),
    idx: int(i),
    vault: !Buf,
    scope: FlushScope
): TabSave =
    case+ ts of
    | TNil() => TabSaveNothing(false)
    | @TCons(doc, path, title, _, rest) =>
        if idx = 0 then let
            val r = flush_cell(doc, path, title, vault, scope)
            prval () = fold@(ts)
        in
            r
        end else let
            val r = flush_plan_at(rest, idx - 1, vault, scope)
            prval () = fold@(ts)
        in
            r
        end

fun flush_scope_plan(ts: !Tabs, idx: int, vault: !Buf, scope: FlushScope): TabSave = let
    val i = tab_ix(idx)
in
    if i >= 0 then
        flush_plan_at(ts, i, vault, scope)
    else
        TabSaveNothing(false)
end

implement tabs_flush_plan(ts, idx, vault, all) =
    case+ all of
    | On() => flush_scope_plan(ts, idx, vault, FlushAll())
    | Off() => flush_scope_plan(ts, idx, vault, FlushDirty())

(* A note is flushed on exit when its file is missing or it has an unsaved copy. *)
fun flush_checked_cell{nD1,tD1:nat}(
    doc: !DocOf(nD1, tD1),
    path: !Buf,
    scope: FlushScope,
    s: NoteState
): TabSave =
    if image_by_state(path, s) then
        TabSaveNothing(true)
    else
        case+ scope of
        | FlushAll() => save_write(doc, path)
        | FlushDirty() =>
            if not(s.exists) orelse s.shadow then
                save_write(doc, path)
            else
                TabSaveNothing(false)

fun flush_scope_checked(ts: !Tabs, idx: int, scope: FlushScope, s: NoteState): TabSave = let
    implement tab_get$work<TabSave> (doc, path, title, scroll) =
        flush_checked_cell(doc, path, scope, s)

    implement tab_get$none<TabSave> () = TabSaveNothing(false)
in
    tabs_get<TabSave>(ts, idx)
end

implement tabs_flush_checked(ts, idx, all, a) =
    case+ all of
    | On() => flush_scope_checked(ts, idx, FlushAll(), answer_note_state(a))
    | Off() => flush_scope_checked(ts, idx, FlushDirty(), answer_note_state(a))

fun copy_here{nD1,tD1:nat}(doc: !DocOf(nD1, tD1), dst: &Buf >> _): void = let
    prval () = doc_bounds(doc)
    val sel = doc_selection(doc)
    val () = buf_ensure(dst, sel.finish - sel.start + 2)
    val cap = buf_cap(dst)
    val n = doc_slice_buf(doc, sel.start, sel.finish, dst, cap)
    val fitted = buf_set_len_checked(dst, n)
in
    if fitted then
        ()
    else
        report_length_outside_capacity()
end

(* Copies the selection of tab idx (nothing past the end). *)
fun tabs_copy_impl{n,i:nat} .<n>. (ts: !TabList(n), idx: int(i), dst: &Buf >> _): void =
    case+ ts of
    | TNil() => ()
    | TCons(doc, _, _, _, rest) =>
        if idx = 0 then
            copy_here(doc, dst)
        else
            tabs_copy_impl(rest, idx - 1, dst)

implement tabs_copy(ts, idx, dst) = let
    val i = tab_ix(idx)
in
    if i >= 0 then tabs_copy_impl(ts, i, dst) else ()
end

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

(* A line prefix of at most 10 bytes from ls that ends by n; 0 for none. *)
typedef MdPrefix(ls:int,n:int) = [r:nat | r <= 10; r == 0 || ls + r <= n] int(r)

(* The digits of a numbered item from i (cnt of them so far, rem steps left): its prefix length
   (digits, the dot and the blank), 0 when it is not one. *)
fun md_digit_prefix_m{nD1,tD1:nat}{i,n,c,rem:nat | n <= SZ_MAX; c + rem == 8} .<rem>. (
    d: !DocOf(nD1, tD1),
    i: int(i),
    n: int(n),
    cnt: int(c),
    rem: int(rem)
): MdPrefix(i - c, n) =
    if rem = 0 then
        0
    else if i >= n then
        0
    else if cnt > 5 then
        0
    else
        case+ text_ix(doc_text_len(d), i) of
        | @{found = false, at = _} => 0
        | @{found = true, at = p} => let
                val c = doc_byte_at(d, p)
            in
                if ige(c, 48) andalso ile(c, 57) then
                    md_digit_prefix_m(d, i + 1, n, cnt + 1, rem - 1)
                else if i + 1 >= n then
                    0
                else if cnt > 0 andalso ieq(c, 46) andalso byte_is(d, i + 1, 32) then
                    cnt + 2
                else
                    0
            end

(* The hashes of a heading from i: its prefix length (hashes and the blank), 0 when it is not one. *)
fun md_hash_prefix_m{nD1,tD1:nat}{i,n,c,rem:nat | n <= SZ_MAX; c + rem == 8} .<rem>. (
    d: !DocOf(nD1, tD1),
    i: int(i),
    n: int(n),
    cnt: int(c),
    rem: int(rem)
): MdPrefix(i - c, n) =
    if rem = 0 then
        0
    else if i >= n then
        0
    else if cnt > 6 then
        0
    else
        case+ text_ix(doc_text_len(d), i) of
        | @{found = false, at = _} => 0
        | @{found = true, at = p} => let
                val c = doc_byte_at(d, p)
            in
                if ieq(c, 35) then
                    md_hash_prefix_m(d, i + 1, n, cnt + 1, rem - 1)
                else if cnt > 0 andalso ieq(c, 32) then
                    cnt + 1
                else
                    0
            end

(* The prefix "- [x] " of a task whose dash is at ls (any status byte), 0 when it is not one. *)
fun md_task_prefix{nD1,tD1:nat}{ls,n:nat | n <= SZ_MAX}(
    d: !DocOf(nD1, tD1),
    ls: int(ls),
    n: int(n)
): MdPrefix(ls, n) =
    if ls >= n then
        0
    else if ls + 5 >= n then
        0
    else if byte_is(d, ls + 1, 32)
        andalso byte_is(d, ls + 2, 91)
        andalso byte_is(d, ls + 4, 93)
        andalso byte_is(d, ls + 5, 32)
    then
        6
    else
        0

(* The prefix of a bullet or quote whose mark is at ls (mark and blank), 0 when no blank
   follows. *)
fun md_mark_prefix{nD1,tD1:nat}{ls,n:nat | ls < n; n <= SZ_MAX}(
    d: !DocOf(nD1, tD1),
    ls: int(ls),
    n: int(n)
): MdPrefix(ls, n) =
    if ls + 1 >= n then
        0
    else if byte_is(d, ls + 1, 32) then
        2
    else
        0

fun md_line_prefix_len{nD1,tD1:nat}{ls,n:nat | n <= SZ_MAX}(
    d: !DocOf(nD1, tD1),
    ls: int(ls),
    n: int(n)
): MdPrefix(ls, n) =
    if ls >= n then
        0
    else
        case+ text_ix(doc_text_len(d), ls) of
        | @{found = false, at = _} => 0
        | @{found = true, at = p0} => let
                val b0 = doc_byte_at(d, p0)
            in
                if ieq(b0, 35) then
                    md_hash_prefix_m(d, ls, n, 0, 8)
                else if ieq(b0, 45) then let
                    val task = md_task_prefix(d, ls, n)
                in
                    if task > 0 then
                        task
                    else
                        md_mark_prefix(d, ls, n)
                end else if ieq(b0, 42) orelse ieq(b0, 62) then
                    md_mark_prefix(d, ls, n)
                else if ige(b0, 48) andalso ile(b0, 57) then
                    md_digit_prefix_m(d, ls, n, 0, 8)
                else
                    0
            end

(* The caret after a prefix of plen bytes replaced the old one, ls..body, of its line: it keeps its
   place in the body (or sits after the new prefix), never past the text end dl. *)
fun caret_after_prefix{s,p,c,b:nat | p <= LINE_PREFIX_MAX; c <= SZ_MAX}{l:nat | l <= SZ_MAX}(
    ls: int(s),
    plen: int(p),
    c: int(c),
    body: int(b),
    dl: int(l)
): [r:nat | r <= l] int(r) =
    if ls >= dl then
        dl
    else if ls + plen >= dl then
        dl
    else if c >= body then
        min(dl, (ls + plen) + (c - body))
    else
        ls + plen

fun doc_apply_line_prefix{p:nat | p <= LINE_PREFIX_MAX}(
    d: &Doc >> Doc,
    pre: string(p),
    plen: int(p)
): void = let
    val c = doc_caret(d)
    val line = doc_line_of(d, c)
    val ls = doc_line_start(d, line)
    val n = doc_text_len(d)
    val old_len = md_line_prefix_len(d, ls, n)
    val body = ls + old_len
    val () = doc_set_caret_move(d, ls)
    val () =
        if igt(old_len, 0) then
            doc_delete_range(d, ls, imin(n, body))
        else
            ()
    val () =
        if plen > 0 then
            doc_insert(d, c_str_ptr(pre), plen)
        else
            ()
    val dl = doc_text_len(d)
in
    doc_set_caret_move(d, caret_after_prefix(ls, plen, c, body, dl))
end

implement tabs_set_line_prefix(ts, idx, pre) = let
    val plen = g1uint2int_size_int(string_length(pre))

    implement tab_at$work<>(doc, path, title, scroll) =
        (doc_apply_line_prefix(doc, pre, plen); doc_request_follow(doc))
in
    tabs_at<>(ts, idx)
end

(* What a discarded target is: a file (only the tab of that very path goes) or a directory (the
   tabs below it go too). *)
datatype DiscardTarget =
    | DiscardFile
    | DiscardTree

fun tab_path_matches_target(path: !Buf, target: !Buf, kind: DiscardTarget): bool = let
    val plen = buf_len(path)
    val tlen = buf_len(target)
in
    if ile(tlen, 0) orelse ilt(plen, tlen) then
        false
    else if ieq(plen, tlen) then
        buffer_equal_from(path, target, 0)
    else
        case+ kind of
        | DiscardFile() => false
        | DiscardTree() =>
            buf_byte_is(path, tlen, 47) andalso buf_range_eq(path, 0, target, 0, tlen)
end

(* In place: matching cells are unlinked and freed, the others kept. *)
fun tabs_discard_at{n:nat} .<n>. (
    ts: &TabList(n) >> [m:nat | m <= n] TabList(m),
    target: !Buf,
    kind: DiscardTarget
): void =
    case+ ts of
    | TNil() => ()
    | @TCons(doc, path, title, sc, rest) =>
        if tab_path_matches_target(path, target, kind) then let
            prval () = fold@(ts)
        in
            case+ ts of
            | ~TCons(doc2, path2, title2, _, tail) => let
                    val () = doc_free(doc2)
                    val () = buf_free(path2)
                    val () = buf_free(title2)
                    val () = ts := tail
                in
                    tabs_discard_at(ts, target, kind)
                end
            | ~TNil() => ts := TNil()
        end else let
            val () = tabs_discard_at(rest, target, kind)
            prval () = fold@(ts)
        in
            ()
        end

fun discard_matching(ts: Tabs, target: !Buf, kind: DiscardTarget): Tabs = let
    var cells = ts
    val () = tabs_discard_at(cells, target, kind)
in
    cells
end

implement tabs_discard_matching(ts, target, is_dir) =
    case+ is_dir of
    | On() => discard_matching(ts, target, DiscardTree())
    | Off() => discard_matching(ts, target, DiscardFile())
