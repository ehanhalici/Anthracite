fun fill_dir_vault_or_cwd(pf: !Ingress | dir: &Buf >> _, vault: !Buf): void = let
    val n = buf_len(vault)
in
    if igt(n, 0) then
        buffer_append_range(dir, vault, 0, n)
    else
        fill_dir_cwd(pf | dir)
end

fun fill_dir(
    pf: !Ingress | dir: &Buf >> _,
    cur: !Buf,
    vault: !Buf,
    use_dir: Toggle,
    sel: int
): void =
    if is_on(use_dir) andalso igt(buf_len(cur), 0) then let
        val n = buf_len(cur)
    in
        buffer_append_range(dir, cur, 0, n)
    end else if ige(sel, 0) andalso igt(buf_len(cur), 0) then
        fill_dir_from_dirname(dir, cur, vault)
    else
        fill_dir_vault_or_cwd(pf | dir, vault)

fun copy_if(ts: !Tabs, idx: int, clip: &Buf >> _, go: Toggle): void =
    if is_on(go) then
        tabs_copy(ts, idx, clip)
    else
        buffer_preserve(clip)

fun cmd_if(ts: Tabs, idx: int, cmd: Cmd, go: Toggle): Tabs =
    if is_on(go) then tabs_cmd(ts, idx, cmd) else ts

fun drop_if(pf: !Ingress | ts: Tabs, ti: int, go: Toggle, kept: &ClosedDocs >> _): Tabs =
    if is_on(go) then
        app_tabs_drop_kept(pf | ts, ti, kept)
    else
        ts

fun tab_keep_one(clock: Clock, ts: Tabs, close: Toggle): Tabs =
    if is_on(close) then
        if ieq(tabs_len(ts), 0) then
            new_empty_tab(clock, ts)
        else
            ts
    else
        ts

fun open_row(pf: !Ingress | ts: Tabs, tree: !Buf, meta: &Buf >> _, row: int, go: Toggle): Tabs =
    if is_on(go) then let
        var cur = buf_make(OPEN_ROW_CUR_INITIAL_BYTES)
        val () = row_path(tree, meta, row, cur)
        val owned = buffer_clone(cur)
        val () = buf_free(cur)
    in
        app_tabs_open(pf | ts, owned)
    end else
        ts

fun click_go(
    f: !Font,
    r: !Rend,
    ts: Tabs,
    idx: int,
    x: int,
    y: int,
    ox: int,
    oy: int,
    pw: int,
    lh: int,
    scratch: &Buf >> _,
    keep: Toggle,
    hitk: &NodeKind >> _,
    hiti: &int >> _,
    go: Toggle
): Tabs =
    if is_on(go) then
        tabs_click_oy(f, r, ts, idx, x, y, ox, oy, pw, lh, scratch, keep, hitk, hiti, 0)
    else let
        val () = buffer_preserve(scratch)
    in
        ts
    end

fun wiki_go(
    pf: !Ingress | ts: Tabs,
    idx: int,
    vault: !Buf,
    go: Toggle,
    kept: &ClosedDocs >> _
): Tabs =
    if is_on(go) then
        wiki_open(pf | ts, idx, vault, 0, kept)
    else
        ts

(* The whole file replaces dst; a missing, empty or unreadable file (or one above 8 MB) leaves dst as it was. *)
fun read_all(pf: !Ingress | path: !Buf, dst: &Buf >> _): void =
    case+ ingress_read_file(pf | buffer_c_string(path), 8000000) of
    | ~FileMissing() => buffer_preserve(dst)
    | ~FileRejected(e) => let
            val () = ingress_reject("clip_image", e, "clipboard_unchanged")
        in
            buffer_preserve(dst)
        end
    | ~FileBytes(b) =>
        if igt(buf_len(b), 0) then let
            val old = dst
            val () = dst := b
        in
            buf_free(old)
        end else let
            val () = buf_free(b)
        in
            buffer_preserve(dst)
        end

fun fill_node_path{nD1,tD1:nat}(
    pf: !Ingress | doc: !DocOf(nD1, tD1),
    ni: int,
    vault: !Buf,
    dst: &Buf >> _
): void = let
    var rel = buf_make(FILL_NODE_PATH_REL_INITIAL_BYTES)
    var full = buf_make(FILL_NODE_PATH_FULL_INITIAL_BYTES)
    val () = take_if(doc, ni, rel, toggle_of(ige(ni, 0)))
    val () = render_resolve(pf | vault, rel, full)
    val () = with_md(full, dst)
    val () = buf_free(rel)
in
    buf_free(full)
end

fun copy_node_here{nD1,tD1:nat}(
    pf: !Ingress | doc: !DocOf(nD1, tD1),
    ni: int,
    vault: !Buf,
    clip: &Buf >> _
): void = let
    var shown = buf_make(COPY_NODE_HERE_SHOWN_INITIAL_BYTES)
    val () = fill_node_path(pf | doc, ni, vault, shown)
    val () = read_all(pf | shown, clip)
in
    buf_free(shown)
end

fun copy_node_file_walk{n:nat} .<n>. (
    pf: !Ingress | ts: !TabList(n),
    idx: int,
    ni: int,
    vault: !Buf,
    clip: &Buf >> _,
    i: int
): void =
    case+ ts of
    | TNil() => buffer_preserve(clip)
    | TCons(doc, _, _, _, rest) =>
        if ieq(i, idx) then
            copy_node_here(pf | doc, ni, vault, clip)
        else
            copy_node_file_walk(pf | rest, idx, ni, vault, clip, iadd(i, 1))

fun copy_node_file(
    pf: !Ingress | ts: !Tabs,
    idx: int,
    ni: int,
    vault: !Buf,
    clip: &Buf >> _,
    i: int
): void = copy_node_file_walk(pf | ts, idx, ni, vault, clip, i)

fun clip_image(
    pf: !Ingress | ts: !Tabs,
    idx: int,
    ni: int,
    vault: !Buf,
    clip: &Buf >> _,
    go: Toggle
): void =
    if is_on(go) then
        copy_node_file(pf | ts, idx, ni, vault, clip, 0)
    else
        buffer_preserve(clip)

fun erase_span(doc: &Doc >> Doc, a: int, b: int): void = let
    val () = doc_set_caret_move(doc, a)
    val () = doc_set_caret_extend(doc, b)
in
    doc_delete(doc)
end

(* The byte span of node ni, None when ni is not a node of the document. *)
fun node_span{nD1,tD1:nat}(doc: !DocOf(nD1, tD1), ni: int): Option_vt(@(int, int)) =
    case+ node_ix(doc_node_count(doc), ni) of
    | @{found = false, at = _} => None_vt()
    | @{found = true, at = k} => Some_vt(@(doc_node_start_at(doc, k), doc_node_end_at(doc, k)))

fun touch_here(doc: &Doc >> Doc): void = let
    val () = doc_touch(doc)
in
    ()
end

(* Erases node ni of the document; a ni that is not a node only touches it. *)
fun erase_node(doc: &Doc >> Doc, ni: int): void =
    case+ node_span(doc, ni) of
    | ~Some_vt(@(a, b)) => erase_span(doc, a, b)
    | ~None_vt() => touch_here(doc)

fun erase_or_touch(doc: &Doc >> Doc, idx: int, ni: int): void =
    if ieq(idx, 0) then
        erase_node(doc, ni)
    else
        touch_here(doc)

(* In place: deletes node ni of tab idx; the tabs before it are touched. *)
fun del_node_walk{n:nat} .<n>. (ts: &TabList(n) >> TabList(n), idx: int, ni: int): void =
    case+ ts of
    | TNil() => ()
    | @TCons(doc, path, title, sc, rest) => let
            val () = erase_or_touch(doc, idx, ni)
        in
            if ieq(idx, 0) then let
                prval () = fold@(ts)
            in
                ()
            end else let
                val () = del_node_walk(rest, isub(idx, 1), ni)
                prval () = fold@(ts)
            in
                ()
            end
        end

fun del_node(ts: Tabs, idx: int, ni: int): Tabs = let
    var cells = ts
    val () = del_node_walk(cells, idx, ni)
in
    cells
end

fun del_go(ts: Tabs, idx: int, ni: int, go: Toggle): Tabs =
    if is_on(go) then del_node(ts, idx, ni) else ts

(* left = source bytes still to copy (length - i). *)
fun strip_into_run{k:nat} .<k>. (left: int(k), src: !Buf, dst: &Buf >> _, i: int): void =
    if left = 0 then
        buffer_preserve(dst)
    else let
        val c = buf_peek(src, i)
    in
        if c < 0 then
            buffer_preserve(dst)
        else let
            val drop =
                ieq(c, 42) orelse ieq(c, 61) orelse ieq(c, 91) orelse ieq(c, 93) orelse ieq(c, 96)
            val () = push_if(dst, toggle_of(not(drop)), c)
        in
            strip_into_run(left - 1, src, dst, iadd(i, 1))
        end
    end

fun strip_into(src: !Buf, dst: &Buf >> _, i: int): void = let
    val [left:int] left = airlock_int(isub(buf_len(src), i))
in
    (* Nothing past i is the empty range: nothing to strip. *)
    if left >= 0 then strip_into_run(left, src, dst, i) else buffer_preserve(dst)
end

fun clear_span_stripped(doc: &Doc >> Doc, lo: int, hi: int): void = let
    var raw: Buf = buf_make(iadd(isub(hi, lo), 2))
    var out: Buf = buf_make(iadd(isub(hi, lo), 2))
    val cap = buf_cap(raw)
    val n = doc_slice_buf(doc, lo, hi, raw, cap)
    val fitted = buf_set_len_checked(raw, n)
    val () =
        if fitted then let
            val () = strip_into(raw, out, 0)
            val () = erase_span(doc, lo, hi)
            val m = buf_len(out)
        in
            doc_insert_buf(doc, out, m)
        end else
            println!("event=clear_span status=failed reason=length_outside_capacity")
    val () = buf_free(raw)
in
    buf_free(out)
end

fun clear_doc(doc: &Doc >> Doc): void = let
    val a0 = doc_anchor(doc)
    val c0 = doc_caret(doc)
    val lo = imin(a0, c0)
    val hi = imax(a0, c0)
in
    if ieq(lo, hi) then let
        val () = doc_touch(doc)
    in
        ()
    end else
        clear_span_stripped(doc, lo, hi)
end
