fn node_covering_impl{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    y: PointY,
    oy: WindowY,
    scroll: DocYD
):<1> Option_vt(NodeIx(nD1)) = let
    val sn = doc_node_count(d)
    val best = node_covering_m(d, doc_layout_edited_line(d), y, oy, scroll, 0, sn, ~1)
in
    if best >= 0 then Some_vt(best) else None_vt()
end

implement node_covering(d, y, oy, scroll) = node_covering_impl(d, y, oy, scroll)

fn click_doc{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    x: CaretX,
    y: PointY,
    ox: PxSumNat,
    pw: Px,
    oy: WindowY,
    scroll: DocYD,
    lh: PxSumNat,
    scratch: &Buf >> _,
    keep: Toggle,
    hiti: &NodeRef >> _
):<1> void = let
    val docy = llint_of_int(y) - llint_of_int(oy) + scroll
    val line = line_at_y_fast(d, docy, lh)
    val colx = doc_text_colx(f, r, d, ox, pw)
    val arr_min = gutter_num_end_x(f, r, colx)
    val is_arrow_col = x >= arr_min andalso x < colx
    val f_ni = (
        if is_arrow_col then
            doc_line_node_foldable(d, line)
        else
            ~1
    ): NodeRefOf(nD1)
    val ni = (
        if f_ni >= 0 then
            f_ni
        else
            case+ node_covering_impl(d, y, oy, scroll) of
              ~Some_vt(x) => x
            | ~None_vt() => ~1
    ): NodeRefOf(nD1)
    val hk = link_kind(d, ni)
    val was_raw = doc_cursor_active(d) andalso not(doc_line_is_preview(d, Off, line))
    val () = hiti := ni
    (* the picture or embed under the pointer, shown as such: the caret goes to its start *)
    val framed = (
        if (is_kind(hk, KImage) orelse is_kind(hk, KEmbed)) andalso not(was_raw) then
            ni
        else
            ~1
    ): NodeRefOf(nD1)
in
    if framed >= 0 then let
        val start = doc_node_start_at(d, framed)
    in
        (* a selection dragged onto it goes on *)
        if is_on(keep) then doc_set_caret_extend(d, start) else doc_set_caret_move(d, start)
    end else if visual_layout_refresh(f, r, d) then let
        val target = visual_click_source(f, d, x, y, colx, oy, scroll, scratch)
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
    x: CaretX,
    y: PointY,
    ox: PxSumNat,
    oy: WindowY,
    pw: Px,
    lh: PxSumNat,
    scratch: &Buf >> _,
    keep: Toggle,
    hiti: &NodeRef >> _
):<1> void =
    case+ ts of
    | TNil() => ()
    | @TCons(doc, path, title, sc, rest) =>
        if k > 0 then let
            val () =
                tabs_click_impl_walk(f, r, rest, k - 1, x, y, ox, oy, pw, lh, scratch, keep, hiti)
            prval () = fold@(ts)
        in
            ()
        end else let
            val () = click_doc(f, r, doc, x, y, ox, pw, oy, sc, lh, scratch, keep, hiti)
            prval () = fold@(ts)
        in
            ()
        end

(* A negative idx names no tab: nothing is clicked, as past the end. *)
implement tabs_click_oy(f, r, ts, idx, x, y, ox, oy, pw, lh, scratch, keep, hiti) =
    if idx >= 0 then let
        var cells = ts
        val () = tabs_click_impl_walk(f, r, cells, idx, x, y, ox, oy, pw, lh, scratch, keep, hiti)
    in
        cells
    end else
        ts

(* ---- The ends of the selection ---- *)

fn no_end():<> SelectionEnd = @{x = 0, y = 0, row = 0, at = 0}

fn no_ends():<> SelectionEnds = @{some = false, first = no_end(), last = no_end()}

fn selection_end{n,t:nat}(
    f: !Font,
    d: !DocOf(n, t),
    at: Sz,
    colx: ColX,
    oy: WindowY,
    scroll: DocYD,
    lh: PxSumNat,
    scratch: &Buf >> _
):<1> SelectionEnd = let
    val point = visual_offset_point(f, d, at, colx, oy, scroll, scratch)
    val row = visual_offset_row(d, at)
    (* clamp: a row higher than the window is as high as one *)
    val high = (
        if row.height > 0 then
            min(row.height, PX_MAX_VALUE)
        else
            lh
    ): PxSumNat
in
    @{x = point.x, y = point.y, row = high, at = at}
end

fn doc_selection_ends{n,t:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(n, t),
    ox: PxSumNat,
    oy: WindowY,
    pw: Px,
    scroll: DocYD,
    lh: PxSumNat,
    scratch: &Buf >> _
):<1> SelectionEnds = let
    val caret = doc_caret(d)
    val anchor = doc_anchor(d)
in
    if caret = anchor then
        no_ends()
    else if visual_layout_refresh(f, r, d) then let
        val colx = doc_text_colx(f, r, d, ox, pw)
        val first = selection_end(f, d, min(caret, anchor), colx, oy, scroll, lh, scratch)
        val last = selection_end(f, d, max(caret, anchor), colx, oy, scroll, lh, scratch)
    in
        @{some = true, first = first, last = last}
    end else
        no_ends()
end

fun selection_ends_walk{n,k:nat} .<n>. (
    f: !Font,
    r: !Rend,
    ts: !TabList(n),
    k: int(k),
    ox: PxSumNat,
    oy: WindowY,
    pw: Px,
    lh: PxSumNat,
    scratch: &Buf >> _
):<1> SelectionEnds =
    case+ ts of
    | TNil() => no_ends()
    | TCons(doc, _, _, sc, rest) =>
        if k > 0 then
            selection_ends_walk(f, r, rest, k - 1, ox, oy, pw, lh, scratch)
        else
            doc_selection_ends(f, r, doc, ox, oy, pw, sc, lh, scratch)

implement tabs_selection_ends(f, r, ts, idx, ox, oy, pw, lh, scratch) =
    if idx >= 0 then
        selection_ends_walk(f, r, ts, idx, ox, oy, pw, lh, scratch)
    else
        no_ends()

(* Whether the line at y shows its source: the line being edited, in edit mode. Its images and
   embeds are not drawn. *)
fn point_is_raw{n,t:nat}(
    d: !DocOf(n, t),
    y: PointY,
    oy: WindowY,
    scroll: DocYD,
    lh: PxSumNat,
    viewmode: ViewMode
):<1> bool =
    if is_view_read(viewmode) orelse not(doc_cursor_active(d)) then
        false
    else let
        val docy = llint_of_int(y) - llint_of_int(oy) + scroll
    in
        not(doc_line_is_preview(d, Off, line_at_y_fast(d, docy, lh)))
    end

fun point_was_raw_m{i:nat} .<i>. (
    ts: !Tabs,
    idx: int(i),
    y: PointY,
    oy: WindowY,
    lh: PxSumNat,
    viewmode: ViewMode
):<1> bool =
    case+ ts of
    | TNil() => false
    | TCons(doc, _, _, sc, rest) =>
        if idx = 0 then
            point_is_raw(doc, y, oy, sc, lh, viewmode)
        else
            point_was_raw_m(rest, idx - 1, y, oy, lh, viewmode)

implement tabs_point_was_raw(ts, idx, y, oy, lh, viewmode) =
    if idx >= 0 then
        point_was_raw_m(ts, idx, y, oy, lh, viewmode)
    else
        false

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
    viewmode,
    cols
) = let
    val page: PageLook = @{view = viewmode, columns = cols}
    val view = @{
        level = 0,
        x = ox,
        y = oy,
        w = pw,
        h = ph,
        scroll = scroll,
        column = @{x = editor_colx(f, r, ox, pw, page), w = editor_colw(f, r, ox, pw, page)},
        lh = lh
    }: ReadViewAt(0)
    var pen_x: PenPos = pen_of(view.column.x)
    var pen_line: DocLine = 0
in
    draw_nodes_impl(f, r, d, view, vault, c, scratch, i, pen_x, pen_line, viewmode, ~1)
end
