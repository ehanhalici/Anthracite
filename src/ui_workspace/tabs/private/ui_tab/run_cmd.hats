(* A caret motion or an edit asks the next frame to bring the caret row into view. *)
fn follow_effect{nD1,tD1:nat}(d: !DocOf(nD1, tD1), effect: CaretEffect):<!ntm,!wrt> void =
    case+ effect of
    | CaretFollows() => doc_request_follow(d)
    | CaretStays() => ()

fn run_cmd(d: &Doc >> Doc, cmd: Cmd):<1> void = let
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

fn run_page{nD1,tD1:nat}{k:nat}(d: !DocOf(nD1, tD1), cmd: Cmd, lines: int(k)):<1> void =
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
        if n > 0 then
            (doc_insert(doc, p, n); doc_request_follow(doc))
        else
            ()
in
    tabs_at<>(ts, idx)
end

implement tabs_ins_buf(ts, idx, b, n) = tabs_ins(ts, idx, bufn_ptr(b), n)

implement tabs_ins_bytes(ts, idx, b) = tabs_ins(ts, idx, bufn_ptr(b), bufn_len(b))

(* clamp: scrolling above the top stops at 0, past the limit at the limit *)
fn tab_scroll_within{v:int}(v: llint(v), lim: DocY):<> DocY =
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
        (doc_drop_follow(doc); scroll := tab_scroll_within(scroll + llint_of_int(dv), lim))
in
    tabs_at<>(ts, idx)
end

implement tabs_get_scroll(ts, idx) = let
    implement tab_get$work<DocY> (doc, path, title, scroll) = scroll

    implement tab_get$none<DocY> () = 0LL
in
    tabs_get<DocY>(ts, idx)
end

(* DOC_PX_MAX (foundation/doc_pixel.sats) *)
macdef DOC_PX_MAX_VALUE = 1152921504606846976LL

implement tabs_get_place(ts, idx) = let
    implement tab_get$work<DocPlace> (doc, path, title, scroll) = doc_place_of(doc, scroll)

    implement tab_get$none<DocPlace> () = @{line = 0, within = 0LL}
in
    tabs_get<DocPlace>(ts, idx)
end

implement tabs_place_top(ts, idx, place) = let
    implement tab_get$work<DocY> (doc, path, title, scroll) = let
        val top = doc_line_top(doc, place.line)
        val within = place.within
    in
        (* clamp: a place asked for before the note was laid out may lie past every document *)
        if within <= DOC_PX_MAX_VALUE then top + within else top
    end

    implement tab_get$none<DocY> () = 0LL
in
    tabs_get<DocY>(ts, idx)
end

implement tabs_to_place(ts, idx, place) = let
    implement tab_at$work<>(doc, path, title, scroll) =
        (doc_drop_follow(doc); doc_request_place(doc, place.line); scroll := place.within)
in
    tabs_at<>(ts, idx)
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

implement tabs_follow(ts, idx) = let
    implement tab_at$work<>(doc, path, title, scroll) = doc_request_follow(doc)
in
    tabs_at<>(ts, idx)
end

(* ---- A keyboard outside the program ---- *)

(* The start of the character the place p is in. *)
fun char_start{n,t:nat}{p:nat | p <= t}{k:nat} .<k>. (
    d: !DocOf(n, t),
    t: int(t),
    p: int(p),
    k: int(k)
):<!ntm> [r:nat | r <= p] int(r) =
    if k = 0 then
        p
    else if p = 0 then
        p
    else if p = t then
        p
    else let
        val byte = doc_byte_at(d, p)
    in
        if byte < 128 then
            p
        else if byte >= 192 then
            p
        else
            char_start(d, t, p - 1, k - 1)
    end

(* The start of the first character from p on. *)
fun char_after{n,t:nat | t <= DOC_TEXT_MAX}{p:nat | p <= t}{k:nat} .<k>. (
    d: !DocOf(n, t),
    t: int(t),
    p: int(p),
    k: int(k)
):<!ntm> [r:nat | p <= r; r <= t] int(r) =
    if k = 0 then
        p
    else if p = t then
        p
    else let
        val byte = doc_byte_at(d, p)
    in
        if byte < 128 then
            p
        else if byte >= 192 then
            p
        else
            char_after(d, t, p + 1, k - 1)
    end

(* A character has at most three bytes behind its first. *)
#define LATER_BYTES 3

fn doc_field{n,t:nat}(d: !DocOf(n, t), at: Nat, len: Nat, dst: &Buf >> _):<1> FieldPlace = let
    prval () = doc_bounds(d)
    val t = doc_text_len(d)
    val caret = doc_caret(d)
    val anchor = doc_anchor(d)
    val span = text_span(caret, anchor)
    val lo = span.start
    val hi = span.finish
in
    if arith_sub(hi, lo) > FIELD_REACH then let
        val () = buffer_clear(dst)
    in
        @{at = lo, anchor = 0, caret = 0}
    end else let
        val window = field_window(t, lo, hi, at, len)
        val start = char_start(d, t, window.start, LATER_BYTES)
        val finish = char_after(d, t, window.finish, LATER_BYTES)
        val () = doc_text_range(d, start, finish, dst)
    in
        @{at = start, anchor = arith_sub(anchor, start), caret = arith_sub(caret, start)}
    end
end

fun tabs_field_m{n,i:nat} .<n>. (
    ts: !TabList(n),
    idx: int(i),
    at: Nat,
    len: Nat,
    dst: &Buf >> _
):<1> FieldPlace =
    case+ ts of
    | TNil() => let
            val () = buffer_clear(dst)
        in
            field_place_none()
        end
    | TCons(doc, _, _, _, rest) =>
        if idx = 0 then
            doc_field(doc, at, len, dst)
        else
            tabs_field_m(rest, idx - 1, at, len, dst)

implement tabs_field(ts, idx, at, len, dst) =
    if idx < 0 then let
        val () = buffer_clear(dst)
    in
        field_place_none()
    end else
        tabs_field_m(ts, idx, at, len, dst)

fn doc_select(d: !Doc, anchor: Nat, caret: Nat):<1> void = let
    val () = doc_set_caret_move(d, anchor)
in
    doc_set_caret_extend(d, caret)
end

(* The bytes are the one character before the caret, and nothing is selected: what the backspace key takes away, so that a
   row of them is undone as one of keys is. *)
fn is_backspace{n,t:nat}(d: !DocOf(n, t), start: Nat, finish: Nat):<!ntm> bool = let
    val caret = doc_caret(d)
in
    if caret <> finish then
        false
    else if caret <> doc_anchor(d) then
        false
    else if start = finish then
        false
    else
        doc_cp_prev(d, caret) = start
end

fn doc_field_edit(d: &Doc >> Doc, edit: FieldEdit, text: ptr, n: Nat):<1> void =
    if n > 0 then let
        val () = doc_select(d, edit.start, edit.finish)
        val () = doc_insert(d, text, n)
    in
        doc_select(d, edit.anchor, edit.caret)
    end else if edit.start = edit.finish then
        doc_select(d, edit.anchor, edit.caret)
    else let
        val () = (
            if is_backspace(d, edit.start, edit.finish) then
                ()
            else
                doc_select(d, edit.start, edit.finish)
        ): void
        val () = doc_backspace(d)
    in
        doc_select(d, edit.anchor, edit.caret)
    end

fn tabs_field_bytes(ts: Tabs, idx: TabIx, edit: FieldEdit, text: ptr, n: Nat):<1> Tabs = let
    implement tab_at$work<>(doc, path, title, scroll) =
        (doc_field_edit(doc, edit, text, n); doc_request_follow(doc))
in
    tabs_at<>(ts, idx)
end

implement tabs_field_edit(ts, idx, edit, text) = let
    val () = buf_index_borrow(text)
    val ts2 = tabs_field_bytes(ts, idx, edit, bufn_ptr(text), bufn_len(text))
    val () = buf_unindex_borrow(text)
in
    ts2
end

(* until: the tabs still to pass before the active one (0: this is it, ~1: it is behind us or
   there is none). *)
fun tabs_sync_cursor_focus_m{n:nat}{u:int | ~1 <= u} .<n>. (
    ts: !TabList(n),
    focused: bool,
    until: int(u)
):<!wrt> void =
    case+ ts of
    | TNil() => ()
    | TCons(doc, _, _, _, rest) => let
            val () = doc_set_cursor_active(doc, if focused andalso until = 0 then On else Off)
        in
            if until >= 0 then
                tabs_sync_cursor_focus_m(rest, focused, until - 1)
            else
                tabs_sync_cursor_focus_m(rest, focused, until)
        end

implement tabs_sync_cursor_focus(ts, focused, active_idx) =
    tabs_sync_cursor_focus_m(ts, focused, active_idx)

datatype TabTextField =
      TabFieldPath
    | TabFieldTitle

fun tabs_get_buf_m{n,i:nat} .<n>. (
    ts: !TabList(n),
    idx: int(i),
    field: TabTextField,
    dst: &Buf >> _
):<1> void =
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

(* ~1 names no tab: dst is cleared. *)
fn tabs_get_buf(ts: !Tabs, idx: TabIx, field: TabTextField, dst: &Buf >> _):<1> void =
    if idx >= 0 then
        tabs_get_buf_m(ts, idx, field, dst)
    else
        buffer_clear(dst)

fun tabs_head_m{n,i:nat} .<n>. (
    ts: !TabList(n),
    idx: int(i),
    most: natLte(4096),
    dst: &Buf >> _
):<1> void =
    case+ ts of
    | TNil() => buffer_clear(dst)
    | TCons(doc, _, _, _, rest) =>
        if idx = 0 then let
            val t = doc_text_len(doc)
            val finish = char_start(doc, t, min(t, most), LATER_BYTES)
        in
            doc_text_range(doc, 0, finish, dst)
        end else
            tabs_head_m(rest, idx - 1, most, dst)

implement tabs_head(ts, idx, most, dst) =
    if idx >= 0 then
        tabs_head_m(ts, idx, most, dst)
    else
        buffer_clear(dst)

fun tabs_is_md_m{n,i:nat} .<n>. (ts: !TabList(n), idx: int(i)):<1> Toggle =
    case+ ts of
    | TNil() => On
    | TCons(doc, _, _, _, rest) =>
        if idx = 0 then
            doc_is_md(doc)
        else
            tabs_is_md_m(rest, idx - 1)

implement tabs_is_md(ts, idx) = if idx >= 0 then tabs_is_md_m(ts, idx) else On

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
    val olen = buf_len(old_p)
    var moved: Buf = buf_make(max(4, buf_len(new_p) + tail))
    val () = buffer_append_all(moved, new_p)
    val () = buffer_append_rest(moved, p, olen)
in
    moved
end

fn rewrite_tab_path(path: &Buf >> _, title: &Buf >> _, old_p: !Buf, new_p: !Buf):<1> void = let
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

fun tabs_rename_at{n:nat} .<n>. (ts: !TabList(n), old_p: !Buf, new_p: !Buf):<1> void =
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

fn resolve_save_path(path: Buf, title: !Buf, vault: !Buf):<1> Buf =
    if buf_len(path) = 0 andalso buf_len(vault) > 0 then let
        var nb = buffer_make_for(buf_len(vault), buf_len(title), 8)
        val () = child_path(vault, title, nb)
        val need_md = not(ends(nb, ".md"))
        val () = buffer_append_string_if(nb, toggle_of(need_md), ".md")
        val () = buf_free(path)
    in
        nb
    end else
        path

(* The flush of one tab (see tabs_flush_plan): an untitled tab without text has nothing to
   keep, so no flush creates a file for it (Ctrl+S names the active one first). *)
fn untitled_blank{nD1,tD1:nat}(path: !Buf, doc: !DocOf(nD1, tD1)):<1> bool =
    buf_len(path) = 0 andalso doc_text_len(doc) = 0

datatype FlushScope =
    | FlushAll
    | FlushDirty

fn flush_dirty_plan(path: !Buf):<1> TabSave =
    if buf_len(path) <= 0 then
        TabSaveNothing(false)
    else
        case+ image_by_name(path) of
        | ~Some_vt(image) =>
            if image then
                TabSaveNothing(true)
            else
                TabSaveCheck(NeedNoteState(need_path_of(path), false))
        | ~None_vt() => TabSaveCheck(NeedNoteState(need_path_of(path), true))

fn flush_cell{nD1,tD1:nat}(
    doc: !DocOf(nD1, tD1),
    path: &Buf >> _,
    title: !Buf,
    vault: !Buf,
    scope: FlushScope
):<1> TabSave =
    if untitled_blank(path, doc) then
        TabSaveNothing(false)
    else let
        val () = path := resolve_save_path(path, title, vault)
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
):<1> TabSave =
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

fn flush_scope_plan(ts: !Tabs, idx: TabIx, vault: !Buf, scope: FlushScope):<1> TabSave =
    if idx >= 0 then
        flush_plan_at(ts, idx, vault, scope)
    else
        TabSaveNothing(false)

implement tabs_flush_plan(ts, idx, vault, all) =
    case+ all of
    | On() => flush_scope_plan(ts, idx, vault, FlushAll())
    | Off() => flush_scope_plan(ts, idx, vault, FlushDirty())

(* A note is flushed on exit when its file is missing or it has an unsaved copy. *)
fn flush_scoped_cell{nD1,tD1:nat}(
    doc: !DocOf(nD1, tD1),
    path: !Buf,
    scope: FlushScope,
    s: NoteState
):<1> TabSave =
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

fn flush_scope_checked(ts: !Tabs, idx: TabIx, scope: FlushScope, s: NoteState):<1> TabSave = let
    implement tab_get$work<TabSave> (doc, path, title, scroll) =
        flush_scoped_cell(doc, path, scope, s)

    implement tab_get$none<TabSave> () = TabSaveNothing(false)
in
    tabs_get<TabSave>(ts, idx)
end

implement tabs_flush_checked(ts, idx, all, a) =
    case+ all of
    | On() => flush_scope_checked(ts, idx, FlushAll(), answer_note_state(a))
    | Off() => flush_scope_checked(ts, idx, FlushDirty(), answer_note_state(a))

fn copy_here{nD1,tD1:nat}(doc: !DocOf(nD1, tD1), dst: &Buf >> _):<1> void = let
    prval () = doc_bounds(doc)
    val sel = doc_selection(doc)
    val () = buf_ensure(dst, sel.finish - sel.start + 2)
in
    doc_text_range(doc, sel.start, sel.finish, dst)
end

(* Copies the selection of tab idx (nothing past the end). *)
fun tabs_copy_impl{n,i:nat} .<n>. (ts: !TabList(n), idx: int(i), dst: &Buf >> _):<1> void =
    case+ ts of
    | TNil() => ()
    | TCons(doc, _, _, _, rest) =>
        if idx = 0 then
            copy_here(doc, dst)
        else
            tabs_copy_impl(rest, idx - 1, dst)

implement tabs_copy(ts, idx, dst) =
    if idx >= 0 then
        tabs_copy_impl(ts, idx, dst)
    else
        ()

(* Var olan ama okunamayan dosya acilmaz: bos belge kaydedilip dosya ezilmesin. *)
fn open_loaded(ts: Tabs, doc: Doc, path: Buf):<1> TabsPut = let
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
fun md_digit_prefix_m{nD1,tD1:nat}{i,n,c,rem:nat | n <= tD1; c + rem == 8} .<rem>. (
    d: !DocOf(nD1, tD1),
    i: int(i),
    n: int(n),
    cnt: int(c),
    rem: int(rem)
):<1> MdPrefix(i - c, n) =
    if rem = 0 then
        0
    else if i >= n then
        0
    else if cnt > 5 then
        0
    else let
        prval () = doc_bounds(d)
        val c = doc_byte_at(d, i)
    in
        if c >= 48 andalso c <= 57 then
            md_digit_prefix_m(d, i + 1, n, cnt + 1, rem - 1)
        else if i + 1 >= n then
            0
        else if cnt > 0 andalso c = 46 andalso byte_is(d, i + 1, 32) then
            cnt + 2
        else
            0
    end

(* The hashes of a heading from i: its prefix length (hashes and the blank), 0 when it is not one. *)
fun md_hash_prefix_m{nD1,tD1:nat}{i,n,c,rem:nat | n <= tD1; c + rem == 8} .<rem>. (
    d: !DocOf(nD1, tD1),
    i: int(i),
    n: int(n),
    cnt: int(c),
    rem: int(rem)
):<1> MdPrefix(i - c, n) =
    if rem = 0 then
        0
    else if i >= n then
        0
    else if cnt > 6 then
        0
    else let
        prval () = doc_bounds(d)
        val c = doc_byte_at(d, i)
    in
        if c = 35 then
            md_hash_prefix_m(d, i + 1, n, cnt + 1, rem - 1)
        else if cnt > 0 andalso c = 32 then
            cnt + 1
        else
            0
    end

(* The prefix "- [x] " of a task whose dash is at ls (any status byte), 0 when it is not one. *)
fn md_task_prefix{nD1,tD1:nat}{ls,n:nat | n <= SZ_MAX}(
    d: !DocOf(nD1, tD1),
    ls: int(ls),
    n: int(n)
):<1> MdPrefix(ls, n) =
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
fn md_mark_prefix{nD1,tD1:nat}{ls,n:nat | ls < n; n <= SZ_MAX}(
    d: !DocOf(nD1, tD1),
    ls: int(ls),
    n: int(n)
):<1> MdPrefix(ls, n) =
    if ls + 1 >= n then
        0
    else if byte_is(d, ls + 1, 32) then
        2
    else
        0

fn md_line_prefix_len{nD1,tD1:nat}{ls,n:nat | n <= tD1}(
    d: !DocOf(nD1, tD1),
    ls: int(ls),
    n: int(n)
):<1> MdPrefix(ls, n) =
    if ls >= n then
        0
    else let
        prval () = doc_bounds(d)
        val b0 = doc_byte_at(d, ls)
    in
        if b0 = 35 then
            md_hash_prefix_m(d, ls, n, 0, 8)
        else if b0 = 45 then let
            val task = md_task_prefix(d, ls, n)
        in
            if task > 0 then
                task
            else
                md_mark_prefix(d, ls, n)
        end else if b0 = 42 orelse b0 = 62 then
            md_mark_prefix(d, ls, n)
        else if b0 >= 48 andalso b0 <= 57 then
            md_digit_prefix_m(d, ls, n, 0, 8)
        else
            0
    end

(* The caret after a prefix of plen bytes replaced the old one, ls..body, of its line: it keeps its
   place in the body (or sits after the new prefix), never past the text end dl. *)
fn caret_after_prefix{s,p,c,b:nat | p <= LINE_PREFIX_MAX; c <= SZ_MAX}{l:nat | l <= SZ_MAX}(
    ls: int(s),
    plen: int(p),
    c: int(c),
    body: int(b),
    dl: int(l)
):<> [r:nat | r <= l] int(r) =
    if ls >= dl then
        dl
    else if ls + plen >= dl then
        dl
    else if c >= body then
        min(dl, (ls + plen) + (c - body))
    else
        ls + plen

fn doc_apply_line_prefix{p:nat | p <= LINE_PREFIX_MAX}(
    d: &Doc >> Doc,
    pre: string(p),
    plen: int(p)
):<1> void = let
    val c = doc_caret(d)
    val line = doc_line_of(d, c)
    val ls = doc_line_start(d, line)
    val n = doc_text_len(d)
    val old_len = md_line_prefix_len(d, ls, n)
    val body = ls + old_len
    val () = doc_set_caret_move(d, ls)
    val () =
        if old_len > 0 then
            doc_delete_range(d, ls, min(n, body))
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

(* What a deleted target is: a file (only the tab of that very path is of it) or a directory (the
   tabs below it are too). *)
datatype DeletedTarget =
    | DeletedFile
    | DeletedTree

fn tab_path_matches_target(path: !Buf, target: !Buf, kind: DeletedTarget):<1> bool = let
    val plen = buf_len(path)
    val tlen = buf_len(target)
in
    if tlen <= 0 orelse plen < tlen then
        false
    else if plen = tlen then
        buffer_equal_from(path, target, 0)
    else
        case+ kind of
        | DeletedFile() => false
        | DeletedTree() =>
            buf_byte_is(path, tlen, 47) andalso buf_range_eq(path, 0, target, 0, tlen)
end

fun tab_is_of_m{n,i:nat} .<n>. (
    ts: !TabList(n),
    i: int(i),
    target: !Buf,
    kind: DeletedTarget
):<1> bool =
    case+ ts of
    | TNil() => false
    | TCons(_, path, _, _, rest) =>
        if i = 0 then
            tab_path_matches_target(path, target, kind)
        else
            tab_is_of_m(rest, i - 1, target, kind)

implement tabs_is_of(ts, i, target, is_dir) =
    case+ is_dir of
    | On() => tab_is_of_m(ts, i, target, DeletedTree())
    | Off() => tab_is_of_m(ts, i, target, DeletedFile())
