fun node_covering_impl{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    y: int,
    oy: int,
    scroll: int
): Option_vt(int) = let
    val sn = doc_node_count(d)
    val best = node_covering_m(d, y, oy, scroll, 0, sn, ~1)
in
    case+ node_ix(sn, best) of
    | @{found = true, at = x} => Some_vt(x)
    | @{found = false, at = _} => None_vt()
end

implement node_covering(d, y, oy, scroll) = node_covering_impl(d, y, oy, scroll)

fun click_place{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    x: int,
    rst: int,
    ren: int,
    colx: int,
    scratch: &Buf >> _,
    keep: Toggle
): void = let
    val pfx = row_quote_prefix(d, rst)
    val p_rst = iadd(rst, pfx)
    val p_ren = imax(p_rst, ren)
    val base_x = row_base_pos(f, r, d, p_rst, p_ren, colx, scratch)
    val scap = buf_cap(scratch)
    val llen = doc_slice_buf(d, p_rst, p_ren, scratch, scap)
    val fitted = buf_set_len_checked(scratch, llen)
    val llen =
        if fitted then
            llen
        else let
            val () = println!("event=buf_length status=failed reason=length_outside_capacity")
        in
            0
        end
    val target_x = isub(x, base_x)
    val off = line_click_offset(f, r, scratch, llen, target_x)
    val i0 = iadd(p_rst, off)
in
    if is_on(keep) then
        doc_set_caret_extend(d, i0)
    else
        doc_set_caret_move(d, i0)
end

fun clicked_source_row{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    line: int,
    docy: int,
    lh: int
): @(int, int) = let
    val start = doc_line_start(d, line)
    val finish =
        if ilt(iadd(line, 1), doc_nlines(d)) then
            doc_line_start(d, iadd(line, 1))
        else
            doc_text_len(d)
    val width = doc_get_wrap(d)
    val row =
        if width > 0 andalso igt(lh, 0) then
            (* clamp: a click above the document top (y above the first row of line 0) lands on the first row *)
            idiv(imax(0, isub(docy, doc_line_y(d, line))), lh)
        else
            0
    val row_start =
        if width > 0 then
            doc_advance_cps(d, start, finish, imul(row, width))
        else
            start
    val row_finish =
        if width > 0 then
            doc_advance_cps(d, row_start, finish, width)
        else
            finish
in
    @(row_start, row_finish)
end

fun click_doc{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    x: int,
    y: int,
    ox: int,
    pw: int,
    oy: int,
    scroll: int,
    lh: int,
    scratch: &Buf >> _,
    keep: Toggle,
    hitk: &NodeKind >> _,
    hiti: &int >> _
): void = let
    val docy = iadd(isub(y, oy), scroll)
    val line = line_at_y_fast(d, docy, lh)
    val colx = editor_colx(f, r, ox, pw)
    val arr_min = gutter_num_end_x(f, r, colx)
    val is_arrow_col = ige(x, arr_min) andalso ilt(x, colx)
    val f_ni = (
        if is_arrow_col then
            doc_line_node_foldable(d, line)
        else
            ~1
    ): int
    val ni = (
        if ige(f_ni, 0) then
            f_ni
        else (
            case+ node_covering_impl(d, y, oy, scroll) of
              ~Some_vt(x) => x
            | ~None_vt() => ~1
        )
    ): int
    val hk = link_kind(d, ni)
    val was_raw = doc_cursor_active(d) andalso not(doc_line_is_preview(d, 0, line))
    val () = (hitk := hk; hiti := ni)
    val @(rst, ren) = clicked_source_row(d, line, docy, lh)
in
    if ige(ni, 0) andalso (is_kind(hk, KImage) orelse is_kind(hk, KEmbed)) andalso not(was_raw)
    then (
        case+ node_ix(doc_node_count(d), ni) of
        | @{found = true, at = x} => doc_set_caret_move(d, doc_node_start_at(d, x))
        | @{found = false, at = _} => ()
    ) else if visual_layout_refresh(f, r, d) then let
        val target = visual_click_source(f, d, x, y, colx, oy, scroll, lh, scratch)
    in
        if is_on(keep) then
            doc_set_caret_extend(d, target)
        else
            doc_set_caret_move(d, target)
    end else
        ()
end

fun click_if{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    doc: !DocOf(nD1, tD1),
    x: int,
    y: int,
    ox: int,
    oy: int,
    pw: int,
    sc: int,
    lh: int,
    scratch: &Buf >> _,
    keep: Toggle,
    hitk: &NodeKind >> _,
    hiti: &int >> _,
    go: Toggle
): void =
    if is_on(go) then
        click_doc(f, r, doc, x, y, ox, pw, oy, sc, lh, scratch, keep, hitk, hiti)
    else
        buffer_preserve(scratch)

fun click_stop{k:nat}(rest: TabList(k), scratch: &Buf >> _): TabList(k) = let
    val () = buffer_preserve(scratch)
in
    rest
end

(* In place: clicks every tab up to idx; the tabs after idx get click_stop. *)
fun tabs_click_impl_walk{n:nat} .<n>. (
    f: !Font,
    r: !Rend,
    ts: &TabList(n) >> TabList(n),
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
    i: int
): void =
    case+ ts of
    | TNil() => ()
    | @TCons(doc, path, title, sc, rest) => let
            val () = click_if(
                f,
                r,
                doc,
                x,
                y,
                ox,
                oy,
                pw,
                sc,
                lh,
                scratch,
                keep,
                hitk,
                hiti,
                toggle_of(ieq(i, idx))
            )
        in
            if ieq(i, idx) then let
                val tail = rest
                val () = rest := click_stop(tail, scratch)
                prval () = fold@(ts)
            in
                ()
            end else let
                val () = tabs_click_impl_walk(
                    f,
                    r,
                    rest,
                    idx,
                    x,
                    y,
                    ox,
                    oy,
                    pw,
                    lh,
                    scratch,
                    keep,
                    hitk,
                    hiti,
                    iadd(i, 1)
                )
                prval () = fold@(ts)
            in
                ()
            end
        end

implement tabs_click_oy(f, r, ts, idx, x, y, ox, oy, pw, lh, scratch, keep, hitk, hiti, i) = let
    var cells = ts
    val () =
        tabs_click_impl_walk(f, r, cells, idx, x, y, ox, oy, pw, lh, scratch, keep, hitk, hiti, i)
in
    cells
end

implement tabs_click(
    f,
    r,
    ts,
    idx,
    x,
    y,
    ox,
    pw,
    scroll_hint,
    lh,
    scratch,
    keep,
    hitk,
    hiti,
    i
) = let
    val () = (* unused parameter: the node is found from y alone *) seen_int(scroll_hint)
in
    tabs_click_oy(f, r, ts, idx, x, y, ox, UI_TOPBAR_HEIGHT, pw, lh, scratch, keep, hitk, hiti, i)
end

fun point_was_raw_m{i:nat} .<i>. (
    ts: !Tabs,
    idx: int(i),
    y: int,
    oy: int,
    lh: int,
    viewmode: ViewMode
): bool =
    case+ ts of
    | TNil() => false
    | TCons(doc, _, _, sc, rest) =>
        if idx = 0 then (
            if is_view_read(viewmode) orelse not(doc_cursor_active(doc)) then
                false
            else let
                val docy = iadd(isub(y, oy), sc)
                val line = line_at_y_fast(doc, docy, lh)
            in
                not(doc_line_is_preview(doc, 0, line))
            end
        ) else
            point_was_raw_m(rest, idx - 1, y, oy, lh, viewmode)

implement tabs_point_was_raw(ts, idx, y, oy, lh, viewmode) = let
    val si = airlock_int(idx)
in
    if si >= 0 then
        point_was_raw_m(ts, si, y, oy, lh, viewmode)
    else
        false
end

implement draw_nodes(
    f,
    r,
    d,
    ox,
    oy,
    pw,
    ph,
    scroll,
    lh,
    vault,
    c,
    scratch,
    i,
    py,
    pa,
    viewmode
) = let
    var px: int = column_x(ox, pw)
    var pl: int = ~1
in
    draw_nodes_impl(
        f,
        r,
        d,
        ox,
        oy,
        pw,
        ph,
        scroll,
        lh,
        vault,
        c,
        scratch,
        i,
        py,
        pa,
        px,
        pl,
        viewmode,
        ~1
    )
end
