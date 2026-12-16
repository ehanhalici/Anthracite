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

fun clicked_source_row{nD1,tD1:nat}{l:nat | l < DOC_LINE_MAX}(
    d: !DocOf(nD1, tD1),
    line: int(l),
    docy: int,
    lh: PxSumNat
): @(int, int) = let
    val start = doc_line_start(d, line)
    val finish =
        if line + 1 < doc_nlines(d) then
            doc_line_start(d, line + 1)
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
    ox: PxSumNat,
    pw: Px,
    oy: int,
    scroll: int,
    lh: PxSumNat,
    scratch: &Buf >> _,
    keep: Toggle,
    hitk: &NodeKind >> _,
    hiti: &int >> _
): void = let
    val docy = iadd(isub(y, oy), scroll)
    val line = line_at_y_fast(d, docy, lh)
    val colx = doc_text_colx(f, r, d, ox, pw)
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
        else
            case+ node_covering_impl(d, y, oy, scroll) of
              ~Some_vt(x) => x
            | ~None_vt() => ~1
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

(* In place: clicks tab k, counted down along the list (nothing past the end). *)
fun tabs_click_impl_walk{n,k:nat} .<n>. (
    f: !Font,
    r: !Rend,
    ts: &TabList(n) >> TabList(n),
    k: int(k),
    x: int,
    y: int,
    ox: PxSumNat,
    oy: int,
    pw: Px,
    lh: PxSumNat,
    scratch: &Buf >> _,
    keep: Toggle,
    hitk: &NodeKind >> _,
    hiti: &int >> _
): void =
    case+ ts of
    | TNil() => ()
    | @TCons(doc, path, title, sc, rest) =>
        if k > 0 then let
            val () = tabs_click_impl_walk(
                f,
                r,
                rest,
                k - 1,
                x,
                y,
                ox,
                oy,
                pw,
                lh,
                scratch,
                keep,
                hitk,
                hiti
            )
            prval () = fold@(ts)
        in
            ()
        end else let
            val () = click_doc(f, r, doc, x, y, ox, pw, oy, sc, lh, scratch, keep, hitk, hiti)
            prval () = fold@(ts)
        in
            ()
        end

(* A negative idx names no tab: nothing is clicked, as past the end. *)
implement tabs_click_oy(f, r, ts, idx, x, y, ox, oy, pw, lh, scratch, keep, hitk, hiti) = let
    val k = tab_ix(idx)
in
    if k >= 0 then let
        var cells = ts
        val () =
            tabs_click_impl_walk(f, r, cells, k, x, y, ox, oy, pw, lh, scratch, keep, hitk, hiti)
    in
        cells
    end else
        ts
end

fun point_was_raw_m{i:nat} .<i>. (
    ts: !Tabs,
    idx: int(i),
    y: int,
    oy: int,
    lh: PxSumNat,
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
    val si = tab_ix(idx)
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
    viewmode,
    cols
) = let
    val view = @{
        x = ox,
        y = oy,
        w = pw,
        h = ph,
        scroll = scroll,
        column = @{x = editor_colx(f, r, ox, pw, cols), w = editor_colw(f, r, ox, pw, cols)},
        lh = lh
    }: ReadView
    var pen_x: int = view.column.x
    var pen_line: int = 0
in
    draw_nodes_impl(f, r, d, view, vault, c, scratch, i, py, pa, pen_x, pen_line, viewmode, ~1)
end
