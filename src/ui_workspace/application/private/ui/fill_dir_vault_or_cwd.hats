fun fill_dir_vault_or_cwd(pf: !Ingress | dir: &Buf >> _, vault: !Buf): void = let
    val n = buf_len(vault)
in
    if n > 0 then
        buffer_append_range_of(dir, vault, 0, n)
    else
        fill_dir_cwd(pf | dir)
end

fun fill_dir(
    pf: !Ingress | dir: &Buf >> _,
    cur: !Buf,
    vault: !Buf,
    use_dir: Toggle,
    sel: TreeSource
): void =
    if is_on(use_dir) andalso buf_len(cur) > 0 then let
        val n = buf_len(cur)
    in
        buffer_append_range_of(dir, cur, 0, n)
    end else if sel >= 0 andalso buf_len(cur) > 0 then
        fill_dir_from_dirname(dir, cur, vault)
    else
        fill_dir_vault_or_cwd(pf | dir, vault)

fun copy_if(ts: !Tabs, idx: TabIx, clip: &Buf >> _, go: Toggle): void =
    if is_on(go) then
        tabs_copy(ts, idx, clip)
    else
        buffer_preserve(clip)

fun drop_if(pf: !Ingress | ts: Tabs, ti: TabIx, go: Toggle, kept: &ClosedDocs >> _): Tabs =
    if is_on(go) then
        app_tabs_drop_kept(pf | ts, ti, kept)
    else
        ts

fun tab_keep_one(ts: Tabs, close: Toggle): Tabs =
    if not(is_on(close)) then
        ts
    else if tabs_len(ts) = 0 then
        new_empty_tab(ts)
    else
        ts

fun click_go(
    f: !Font,
    r: !Rend,
    ts: Tabs,
    idx: TabIx,
    x: Px,
    y: Px,
    ox: PxSumNat,
    oy: WindowY,
    pw: Px,
    lh: PxSumNat,
    scratch: &Buf >> _,
    keep: Toggle,
    hiti: &TabIx >> _,
    go: Toggle
): Tabs =
    if is_on(go) then
        tabs_click_oy(f, r, ts, idx, x, y, ox, oy, pw, lh, scratch, keep, hiti)
    else let
        val () = buffer_preserve(scratch)
    in
        ts
    end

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
        if buf_len(b) > 0 then let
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
    ni: TabIx,
    vault: !Buf,
    dst: &Buf >> _
): void = let
    var rel: Buf = buf_make(FILL_NODE_PATH_REL_INITIAL_BYTES)
    var full = buf_make(FILL_NODE_PATH_FULL_INITIAL_BYTES)
    val () = (
        case+ node_ix(doc_node_count(doc), ni) of
        | @{found = false, at = _} => buffer_preserve(rel)
        | @{found = true, at = k} => take_path(doc, k, rel)
    )
    (* why: a link that is not told leaves full empty, and then dst: a path to nothing *)
    val _ = render_resolve(pf | vault, rel, full)
    val () = with_md(full, dst)
    val () = buf_free(rel)
in
    buf_free(full)
end

fun copy_node_here{nD1,tD1:nat}(
    pf: !Ingress | doc: !DocOf(nD1, tD1),
    ni: TabIx,
    vault: !Buf,
    clip: &Buf >> _
): void = let
    var shown = buf_make(COPY_NODE_HERE_SHOWN_INITIAL_BYTES)
    val () = fill_node_path(pf | doc, ni, vault, shown)
    val () = read_all(pf | shown, clip)
in
    buf_free(shown)
end

fun copy_node_file_walk{n,i:nat | n + i <= TABS_MAX} .<n>. (
    pf: !Ingress | ts: !TabList(n),
    idx: TabIx,
    ni: TabIx,
    vault: !Buf,
    clip: &Buf >> _,
    i: int(i)
): void =
    case+ ts of
    | TNil() => buffer_preserve(clip)
    | TCons(doc, _, _, _, rest) =>
        if i = idx then
            copy_node_here(pf | doc, ni, vault, clip)
        else
            copy_node_file_walk(pf | rest, idx, ni, vault, clip, i + 1)

fun copy_node_file(
    pf: !Ingress | ts: !Tabs,
    idx: TabIx,
    ni: TabIx,
    vault: !Buf,
    clip: &Buf >> _
): void = let
    val () = tabs_bounded(ts)
in
    copy_node_file_walk(pf | ts, idx, ni, vault, clip, 0)
end

fun clip_image(
    pf: !Ingress | ts: !Tabs,
    idx: TabIx,
    ni: TabIx,
    vault: !Buf,
    clip: &Buf >> _,
    go: Toggle
): void =
    if is_on(go) then
        copy_node_file(pf | ts, idx, ni, vault, clip)
    else
        buffer_preserve(clip)

fun erase_span(doc: &Doc >> Doc, a: DocPos, b: DocPos): void = let
    val () = doc_set_caret_move(doc, a)
    val () = doc_set_caret_extend(doc, b)
in
    doc_delete(doc)
end

(* The byte span of node ni, None when ni is not a node of the document. *)
fun node_span{nD1,tD1:nat}(doc: !DocOf(nD1, tD1), ni: TabIx): Option_vt(@(DocPos, DocPos)) =
    case+ node_ix(doc_node_count(doc), ni) of
    | @{found = false, at = _} => None_vt()
    | @{found = true, at = k} => Some_vt(@(doc_node_start_at(doc, k), doc_node_end_at(doc, k)))

fun touch_here(doc: &Doc >> Doc): void = let
    val () = doc_touch(doc)
in
    ()
end

(* Erases node ni of the document; a ni that is not a node only touches it. *)
fun erase_node(doc: &Doc >> Doc, ni: TabIx): void =
    case+ node_span(doc, ni) of
    | ~Some_vt(@(a, b)) => erase_span(doc, a, b)
    | ~None_vt() => touch_here(doc)

fun erase_or_touch(doc: &Doc >> Doc, idx: TabIx, ni: TabIx): void =
    if idx = 0 then
        erase_node(doc, ni)
    else
        touch_here(doc)

(* In place: deletes node ni of tab idx; the tabs before it are touched. *)
fun del_node_walk{n,i:nat} .<n>. (ts: &TabList(n) >> TabList(n), idx: int(i), ni: TabIx): void =
    case+ ts of
    | TNil() => ()
    | @TCons(doc, path, title, sc, rest) => let
            val () = erase_or_touch(doc, idx, ni)
        in
            if idx = 0 then let
                prval () = fold@(ts)
            in
                ()
            end else let
                val () = del_node_walk(rest, arith_sub(idx, 1), ni)
                prval () = fold@(ts)
            in
                ()
            end
        end

fun del_node(ts: Tabs, idx: TabIx, ni: TabIx): Tabs =
    if idx < 0 then
        ts
    else let
        var cells = ts
        val () = del_node_walk(cells, idx, ni)
    in
        cells
    end

fun del_go(ts: Tabs, idx: TabIx, ni: TabIx, go: Toggle): Tabs =
    if is_on(go) then del_node(ts, idx, ni) else ts

(* Byte n - left of src and the bytes after it (the measure left). *)
fun strip_into_run{k,n:nat | k <= n} .<k>. (
    left: int(k),
    src: !Buf,
    dst: &Buf >> _,
    n: int(n)
): void =
    if left = 0 then
        buffer_preserve(dst)
    else let
        val c = buf_peek(src, arith_sub(n, left))
    in
        if c < 0 then
            buffer_preserve(dst)
        else let
            val drop = c = 42 orelse c = 61 orelse c = 91 orelse c = 93 orelse c = 96
            val () = push_if(dst, toggle_of(not(drop)), c)
        in
            strip_into_run(arith_sub(left, 1), src, dst, n)
        end
    end

(* The bytes of src without the markup bytes * = [ ] `, after the bytes of dst. *)
fun strip_into(src: !Buf, dst: &Buf >> _): void = let
    val n = buf_len(src)
in
    strip_into_run(n, src, dst, n)
end

fun clear_span_stripped{a,b:nat | a <= b; b <= SZ_MAX}(
    doc: &Doc >> Doc,
    lo: int(a),
    hi: int(b)
): void = let
    val room = arith_add(arith_sub(hi, lo), 2)
    var raw: Buf = buf_make(room)
    var out: Buf = buf_make(room)
    val cap = buf_cap(raw)
    val n = doc_slice_buf(doc, lo, hi, raw, cap)
    val () = buf_extend(raw, n)
    val () = strip_into(raw, out)
    val () = erase_span(doc, lo, hi)
    val m = buf_len(out)
    val () = doc_insert_buf(doc, out, m)
    val () = buf_free(raw)
in
    buf_free(out)
end

fun clear_doc(doc: &Doc >> Doc): void = let
    val sel = doc_selection(doc)
    prval () = doc_bounds(doc)
in
    if sel.start = sel.finish then
        doc_touch(doc)
    else
        clear_span_stripped(doc, sel.start, sel.finish)
end
