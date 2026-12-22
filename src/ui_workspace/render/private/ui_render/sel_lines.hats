staload "data_font/text/font_text_draw.sats"

fn draw_selection{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    colx: ColX,
    oy: WindowY,
    scroll: DocYD,
    scratch: &Buf >> _
):<1> void =
    if visual_layout_refresh(f, r, d) then
        visual_draw_selection(f, r, d, colx, oy, scroll, scratch)
    else
        ()

(* The block caret: the caret's blue, see-through so the character under it stays readable. *)
macdef COL_CARET_BLOCK = col_rgba(0x5C, 0x93, 0xED, 0x70)

(* The width of the character at the caret as the editor's face draws it; a zero's advance at a
   line end, at the text end, or for a character the face gives no width. *)
fn caret_cell_w{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    scratch: &Buf >> _
):<1> PxPos = let
    val tl = doc_text_len(d)
in
    case+ text_ix(tl, doc_caret(d)) of
    | @{found = false, at = _} => zero_advance(f, r)
    | @{found = true, at = q} => let
            val b = doc_byte_at(d, q)
        in
            if b = 10 then
                zero_advance(f, r)
            else let
                val e = doc_cp_next(d, q)
                val () = buffer_clear(scratch)
                val () = doc_buf_push_range_m(d, q, e, scratch)
                val n = buf_len(scratch)
                val w = font_width_buf(f, r, scratch, n)
            in
                if w > 0 then w else zero_advance(f, r)
            end
        end
end

fn draw_caret{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    colx: ColX,
    oy: WindowY,
    scroll: DocYD,
    lh: PxSumNat,
    shape: CaretShape,
    scratch: &Buf >> _
):<1> void = let
    var cx: int = 0
    var cy: int = 0
    val () = caret_xy(f, r, d, colx, oy, scroll, lh, scratch, cx, cy)
    val bar = if igt(lh, 0) then lh else 1
in
    case+ shape of
    | CaretBar() => rend_rect(r, cx, cy, 2, bar, col_caret())
    | CaretBlock() => rend_rect(r, cx, cy, caret_cell_w(f, r, d, scratch), bar, COL_CARET_BLOCK)
end

fun find_first_vis_m{nD1,tD1:nat}{l:nat}{h:int | l <= h; h <= nD1} .<h-l>. (
    d: !DocOf(nD1, tD1),
    lo: int(l),
    hi: int(h),
    target_y: DocYD
):<1> [r:int | l <= r; r <= h] int(r) =
    if lo < hi then let
        prval () = doc_bounds(d)
        val mid = bsearch_mid_lt(lo, hi)
        val known = doc_visual_node_bottom(d, mid)
        val bottom = (
            if known.found then
                llint_of_any_int(known.value)
            else
                doc_node_top_at(d, mid) + doc_node_extent_at(d, mid)
        ): DocYD
    in
        if bottom < target_y then
            find_first_vis_m(d, mid + 1, hi, target_y)
        else
            find_first_vis_m(d, lo, mid, target_y)
    end else
        lo

(* The first node of [0, hi) whose bottom reaches target_y; 0 when hi is past the node table. *)
fn find_first_vis{nD1,tD1:nat}{h:nat}(
    d: !DocOf(nD1, tD1),
    hi: int(h),
    target_y: DocYD
):<1> [r:nat | r <= h] int(r) =
    if hi <= doc_node_count(d) then
        find_first_vis_m(d, 0, hi, target_y)
    else
        0

fun rewind_line_start_m{nD1,tD1:nat}{i:nat | i <= nD1} .<i>. (
    d: !DocOf(nD1, tD1),
    idx: int(i),
    target_line: int
):<1> [r:nat | r <= i] int(r) =
    if idx <= 0 then
        0
    else let
        val prev = idx - 1
        val pline = doc_line_of(d, doc_node_start_at(d, prev))
    in
        if ieq(pline, target_line) then
            rewind_line_start_m(d, prev, target_line)
        else
            idx
    end

implement first_vis_node(d, scroll) = let
    val n = doc_nnodes(d)
in
    if ile(n, 0) then
        0
    else if scroll <= 0LL then
        0
    else let
        val raw_idx = find_first_vis(d, n, scroll)
    in
        if raw_idx >= n then
            raw_idx
        else
            case+ node_ix(doc_node_count(d), raw_idx) of
            | @{found = true, at = x} =>
                rewind_line_start_m(d, x, doc_line_of(d, doc_node_start_at(d, x)))
            | @{found = false, at = _} => raw_idx
    end
end

fn draw_flash_line{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    view: ReadView,
    scratch: &Buf >> _,
    now: Instant
):<1> void = let
    var f_st: int = 0
    var f_en: int = 0
    val fl = doc_get_flash_span(d, now, f_st, f_en)
in
    if not(ige(fl, 0) andalso ilt(fl, doc_nlines(d))) then
        ()
    else let
        val fy = docpx_window(view.y, doc_line_top(d, doc_line_ix(d, fl)), view.scroll)
        val fh = max(view.lh, docpx_height(doc_line_extent(d, doc_line_ix(d, fl))))
        val () = rend_rect(r, view.column.x, fy, view.column.w, fh, col_flash_line())
        val wcol = col_flash_word()
    in
        if ile(f_en, f_st) then
            ()
        else if visual_layout_refresh(f, r, d) then
            visual_draw_band(f, r, d, f_st, f_en, read_place(view), 0, 0, wcol, scratch)
        else
            ()
    end
end

fn draw_doc_content{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    view: ReadView,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    viewmode: ViewMode,
    py: &int >> _,
    pa: &int >> _,
    pen_x: &PenPos >> _,
    pen_line: &int >> _,
    hovy: int
):<1> void = let
    val now = cache_frame_now(c)
    val () = draw_flash_line(f, r, d, view, scratch, now)
in
    if doc_nnodes(d) > 0 then let
        val start_i = first_vis_node(d, view.scroll)
    in
        draw_nodes_impl(
            f,
            r,
            d,
            view,
            vault,
            c,
            scratch,
            start_i,
            py,
            pa,
            pen_x,
            pen_line,
            viewmode,
            hovy
        )
    end else if visual_layout_refresh(f, r, d) then
        (* the drawn width is not needed here *)
        seen_int(visual_draw_slice(
            f,
            r,
            d,
            0,
            doc_text_len(d),
            read_place(view),
            col_text(),
            scratch
        ))
    else
        ()
end

(* The reading view (heading_top_pad.hats declares it). *)
implement draw_read_view(f, r, d, view, selection, vault, c, scratch, viewmode, hovy) = let
    var py: int = view.y
    var pa: int = 0
    (* Where the text of line pen_line goes on after an inline formula, when the document has no
       rows yet to place it; the column's left edge when nothing was drawn before it. *)
    var pen_x: PenPos = pen_of(view.column.x)
    var pen_line: int = 0
    val () =
        case+ selection of
        | ReadSelectionOwn() => draw_selection(f, r, d, view.column.x, view.y, view.scroll, scratch)
        | ReadSelectionNone() => ()
    val () =
        draw_doc_content(f, r, d, view, vault, c, scratch, viewmode, py, pa, pen_x, pen_line, hovy)
    val () = (* the last pen position after the final node is not needed *) seen_int(py)
    val () = seen_int(pa)
in
end

(* Line numbers stay faint beside the text; the caret's line number is the caret's blue. *)
macdef COL_GUTTER_FAINT = col_rgba(0x8E, 0x90, 0x96, 0x48)

macdef COL_GUTTER_CARET = col_rgba(0x5B, 0x92, 0xEC, 0xFF)

(* The caret's line, or ~1 when no line number is marked (read view, inactive cursor). *)
typedef GutterCaret = [c:int | c >= ~1] int(c)

fn gutter_color{l:nat}(line: int(l), caret: GutterCaret):<1> uint =
    if line = caret then
        COL_GUTTER_CARET
    else
        COL_GUTTER_FAINT

(* Whether the indent guides are drawn: in the edit view only. *)
datatype GuideMode =
    | GuidesOff
    | GuidesOn

(* One indent guide: a 1 px line down the whole line, at the x of the text offset p. *)
fn draw_guide_at{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int,
    colx: ColX,
    oy: WindowY,
    scroll: DocYD,
    yy: int,
    step: int,
    scratch: &Buf >> _
):<1> void = let
    val pt = visual_offset_point(f, d, p, colx, oy, scroll, scratch)
in
    rend_rect(r, pt.x, yy, 1, step, col_tree_guide())
end

(* The guides of a line's leading spaces and tabs from p: one at every indent level, that is
   where the count k of spaces since the last level (or tab) is 0. A tab starts a new level. *)
fun draw_guides_m
    {nD1,tD1:nat}
    {p:nat}
    {t:int | p <= t; t <= tD1}
    {k:nat}
    {s:int | k < s; s <= 8}
    .<t-p>.
(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    p: int(p),
    t: int(t),
    k: int(k),
    indent: int(s),
    colx: ColX,
    oy: WindowY,
    scroll: DocYD,
    yy: int,
    step: int,
    scratch: &Buf >> _
):<1> void =
    if p >= t then
        ()
    else let
        prval () = doc_bounds(d)
        val b = doc_byte_at(d, p)
    in
        if b = 32 orelse b = 9 then let
            val () =
                if k = 0 then
                    draw_guide_at(f, r, d, p, colx, oy, scroll, yy, step, scratch)
                else
                    ()
            val next = (
                if b = 9 then
                    0
                else if k + 1 < indent then
                    k + 1
                else
                    0
            ): [j:nat | j < s] int(j)
        in
            draw_guides_m(f, r, d, p + 1, t, next, indent, colx, oy, scroll, yy, step, scratch)
        end else
            ()
    end

(* The indent guides of a line with leading whitespace; a line without (a blank one too) has
   none. *)
fn draw_line_guides{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    line: int,
    indent: IndentSpaces,
    colx: ColX,
    oy: WindowY,
    scroll: DocYD,
    yy: int,
    step: int,
    scratch: &Buf >> _
):<1> void = let
    val t = doc_text_len(d)
    val s = doc_line_start(d, doc_line_ix(d, line))
in
    if s < t then
        draw_guides_m(f, r, d, s, t, 0, indent, colx, oy, scroll, yy, step, scratch)
    else
        ()
end

fn draw_gutter_num{l:nat | l < DOC_LINE_MAX}(
    f: !Font,
    r: !Rend,
    line: int(l),
    colx: TextX,
    yy: int,
    color: uint,
    scratch: &Buf >> _
):<1> void = let
    val () = buffer_clear(scratch)
    val () = buffer_append_integer(scratch, line + 1)
    val slen = buf_len(scratch)
    val tw = font_width_buf(f, r, scratch, slen)
    val num_end = gutter_num_end_x(f, r, colx)
    val tx = num_end - tw
in
    (* the drawn width is not needed here *)
    seen_int(font_draw_buf(f, r, tx, yy, scratch, slen, color))
end

fn draw_gutter_line{nD1,tD1:nat}{l:nat | l < DOC_LINE_MAX}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    line: int(l),
    colx: TextX,
    oy: WindowY,
    scroll: DocYD,
    ph: PxNat,
    caret: GutterCaret,
    guides: GuideMode,
    indent: IndentSpaces,
    scratch: &Buf >> _
):<1> void = let
    val step = docpx_height(doc_line_extent(d, line))
in
    if step > 0 then let
        (* how far the line is below the view's top *)
        val below = docpx_offset(doc_line_top(d, line), scroll)
    in
        if below < 0 - step then
            ()
        else if below > ph then
            ()
        else let
            val yy = docpx_window(oy, doc_line_top(d, line), scroll)
            val () =
                case+ guides of
                | GuidesOn() =>
                    draw_line_guides(f, r, d, line, indent, colx, oy, scroll, yy, step, scratch)
                | GuidesOff() => ()
        in
            draw_gutter_num(f, r, line, colx, yy, gutter_color(line, caret), scratch)
        end
    end else
        ()
end

fun draw_gutter_range_m{nD1,tD1:nat}{i:nat}{n:int | i <= n; n <= DOC_LINE_MAX} .<n-i>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    li: int(i),
    en: int(n),
    colx: TextX,
    oy: WindowY,
    scroll: DocYD,
    ph: PxNat,
    caret: GutterCaret,
    guides: GuideMode,
    indent: IndentSpaces,
    scratch: &Buf >> _
):<1> void =
    if li < en then let
        val () = draw_gutter_line(f, r, d, li, colx, oy, scroll, ph, caret, guides, indent, scratch)
    in
        draw_gutter_range_m(
            f,
            r,
            d,
            li + 1,
            en,
            colx,
            oy,
            scroll,
            ph,
            caret,
            guides,
            indent,
            scratch
        )
    end else
        ()

fn draw_line_gutter{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    colx: TextX,
    oy: WindowY,
    ph: PxNat,
    scroll: DocYD,
    lh: PxSumNat,
    caret: GutterCaret,
    guides: GuideMode,
    indent: IndentSpaces,
    scratch: &Buf >> _
):<1> void = let
    val n = doc_nlines(d)
    (* clamp: the line before the first visible one does not exist when the view is within one line of the document top *)
    val first = line_at_y_fast(d, scroll, lh)
    val start_li = (if first > 0 then first - 1 else 0): [k:nat | k < DOC_LINE_MAX] int(k)
    val past = line_at_y_fast(d, scroll + llint_of_any_int(ph), lh) + 2
    val end_li = (if n < past then n else past): [k:nat | k <= DOC_LINE_MAX] int(k)
in
    if start_li <= end_li then
        draw_gutter_range_m(
            f,
            r,
            d,
            start_li,
            end_li,
            colx,
            oy,
            scroll,
            ph,
            caret,
            guides,
            indent,
            scratch
        )
    else
        ()
end

fn draw_document_prepared_ex{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ox: PxSumNat,
    oy: WindowY,
    pw: Px,
    ph: PxNat,
    scroll: DocY,
    lh: PxSumNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    viewmode: ViewMode,
    height: DocY,
    column: TextColumn,
    shover: Toggle,
    sdrag: Toggle,
    hovy: int,
    look: EditorLook
):<1> void = let
    val colx = column.x
    val () = rend_clip_push(r, ox, oy, pw, ph)
    val show_active = is_view_edit(viewmode) andalso doc_cursor_active(d)
    val caret: GutterCaret =
        if show_active then
            doc_line_of(d, doc_caret(d))
        else
            ~1
    (* the guides read the visual rows: the edit view brings them up to date first *)
    val guides =
        if is_view_edit(viewmode) andalso visual_layout_refresh(f, r, d) then
            GuidesOn()
        else
            GuidesOff()
    (* the line numbers are the edit view's; the read view leaves their room blank, so the text
       stays in place when the view changes *)
    val () =
        if is_view_edit(viewmode) then
            draw_line_gutter(f, r, d, colx, oy, ph, scroll, lh, caret, guides, look.indent, scratch)
        else
            ()
    val selection =
        if is_view_read(viewmode) orelse doc_cursor_active(d) then
            ReadSelectionOwn()
        else
            ReadSelectionNone()
    val view = @{
        level = 0,
        x = ox,
        y = oy,
        w = pw,
        h = ph,
        scroll = scroll,
        column = column,
        lh = lh
    }
    val () = draw_read_view(f, r, d, view, selection, vault, c, scratch, viewmode, hovy)
    val () =
        if show_active then
            draw_caret(f, r, d, colx, oy, scroll, lh, look.caret, scratch)
        else
            ()
    val () = rend_clip_pop(r)
in
    if height > llint_of_int(ph) then
        ui_scroll_bar(r, ox + pw - 8, oy, 8, ph, Vertical, height, ph, scroll, shover, sdrag)
    else
        ()
end

(* The work scope of a reading view of d whose top is at scroll, ph high: the document's own,
   anchored on the line at its top (none before its first layout), so the band around the view is
   laid out first and shaped heights move the line and the view together. *)
fn read_view_scope{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    enabled: bool,
    scroll: DocY,
    ph: PxNat,
    lh: PxSumNat
):<1> EmbedWorkScope = let
    val line =
        if doc_layout_cache_extent(d) > 0LL then
            line_at_y_fast(d, scroll, lh)
        else
            ~1
in
    @{
        active = enabled,
        document = doc_identity(d),
        anchorLine = line,
        scroll = (
            if ilt(line, 0) then
                scroll
            else
                scroll - doc_line_top(d, doc_line_ix(d, line))
        ): DocYD,
        height = ph,
        foreground = true,
        childDelta = 0,
        band = EmbedWorkVisible()
    }
end

fn draw_document_scrolled_ex{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ox: PxSumNat,
    oy: WindowY,
    pw: Px,
    ph: PxNat,
    scroll: DocY,
    lh0: PxSumNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    mode: ViewMode,
    shover: Toggle,
    sdrag: Toggle,
    hovy: int,
    look: EditorLook,
    out_h: &DocY >> _
):<1> DocPx = let
    val lh: PxSumNat = font_pane_document_line_px(f, lh0)
    val colx = editor_colx(f, r, ox, pw, look.columns)
    val width = editor_colw(f, r, ox, pw, look.columns)
    val state = work_state(c)
    val scope = read_view_scope(d, state.enabled, scroll, ph, lh)
    val () = work_set_scope(c, scope)
    val raw_height = prepare_document_layout(f, d, c, r, vault, lh, width, mode)
    val wanted: DocViewY =
        if state.enabled then
            work_top(d, scope)
        else
            scroll
    val view = follow_view(
        f,
        r,
        d,
        c,
        vault,
        lh,
        width,
        mode,
        ph,
        scope,
        @{top = follow_clamp(wanted, raw_height, lh), height = raw_height}
    )
    val adjusted = view.top
    (* clamp: a pane shorter than one line leaves no bottom padding *)
    val total_height = view.height + llint_of_int(max(0, ph - lh))
    val () = out_h := total_height
    val () = draw_document_prepared_ex(
        f,
        r,
        d,
        ox,
        oy,
        pw,
        ph,
        adjusted,
        lh,
        vault,
        c,
        scratch,
        mode,
        total_height,
        @{x = colx, w = width},
        shover,
        sdrag,
        hovy,
        look
    )
    val () = work_set_scope(c, state.scope)
in
    adjusted
end

fn draw_document_scrolled{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ox: PxSumNat,
    oy: WindowY,
    pw: Px,
    ph: PxNat,
    scroll: DocY,
    lh0: PxSumNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    mode: ViewMode
):<1> DocPx = let
    var dummy_h: DocY = 0LL
in
    draw_document_scrolled_ex(
        f,
        r,
        d,
        ox,
        oy,
        pw,
        ph,
        scroll,
        lh0,
        vault,
        c,
        scratch,
        mode,
        Off,
        Off,
        ~1,
        editor_look_default(),
        dummy_h
    )
end

implement draw_doc(f, r, d, ox, oy, pw, ph, scroll, lh, vault, c, scratch, mode) = let
    (* where the view came to rest is not needed here *)
    val _ = draw_document_scrolled(f, r, d, ox, oy, pw, ph, scroll, lh, vault, c, scratch, mode)
in
end

(* How a tab frame is drawn: the active tab, the tab under the pointer, or a plain one. *)
datatype TabLook =
      TabLookActive
    | TabLookHovered
    | TabLookPlain

(* The left edge of a frame: a separator line follows a plain frame, nothing follows the others. *)
datatype TabEdge =
      TabEdgeSeparated
    | TabEdgeBare

fn tab_edge_after(look: TabLook):<> TabEdge =
    case+ look of
    | TabLookPlain() => TabEdgeSeparated()
    | TabLookActive() => TabEdgeBare()
    | TabLookHovered() => TabEdgeBare()

fn draw_tab_bg_and_sep(
    r: !Rend,
    bx: PxSum,
    tab_w: TabBoxW,
    tb_h: ChromeTopH,
    look: TabLook,
    edge: TabEdge
):<1> void =
    case+ look of
    | TabLookActive() => let
            val () = rend_rrect_ex(
                r,
                bx,
                4,
                tab_w,
                arith_sub(tb_h, 4),
                8,
                8,
                0,
                0,
                col_bg(),
                col_bg(),
                1,
                col_line(),
                1
            )
        in
            rend_rect(r, arith_add(bx, 1), arith_sub(tb_h, 1), arith_sub(tab_w, 2), 1, col_bg())
        end
    | TabLookHovered() => rend_rrect(
            r,
            arith_add(bx, 2),
            6,
            max(1, arith_sub(tab_w, 4)),
            max(1, arith_sub(tb_h, 12)),
            6,
            col_tab_hover()
        )
    | TabLookPlain() =>
        case+ edge of
        | TabEdgeSeparated() =>
            rend_rect(r, bx, arith_ndiv(arith_sub(tb_h, 16), 2), 1, 16, col_line())
        | TabEdgeBare() => ()

fn draw_tab_close_btn(
    f: !Font,
    r: !Rend,
    bx: PxSum,
    tab_w: TabBoxW,
    tb_h: ChromeTopH,
    hx: int,
    hy: int
):<1> void = let
    val pill_x = arith_sub(arith_add(bx, tab_w), 22)
    val pill_y = arith_ndiv(arith_sub(tb_h, 18), 2)
    val over_x =
        ige(hx, arith_sub(arith_add(bx, tab_w), 24))
            andalso ilt(hx, arith_add(bx, tab_w))
            andalso ige(hy, 0)
            andalso ilt(hy, tb_h)
    val () =
        if over_x then
            rend_rrect(r, pill_x, pill_y, 18, 18, 5, col_surface_hi())
        else
            ()
    val xcol = if over_x then col_heading() else col_muted()
in
    ui_draw_icon(
        f,
        r,
        UI_ICON_CLOSE,
        arith_sub(arith_add(bx, tab_w), 17),
        arith_ndiv(arith_sub(tb_h, 8), 2),
        8,
        xcol
    )
end

fn tab_is_hovered(bx: PxSum, tab_w: TabBoxW, tb_h: ChromeTopH, hx: int, hy: int):<1> bool =
    ige(hx, bx) andalso ilt(hx, arith_add(bx, tab_w)) andalso ige(hy, 0) andalso ilt(hy, tb_h)

fn tab_look(
    i: int,
    active: int,
    bx: PxSum,
    tab_w: TabBoxW,
    tb_h: ChromeTopH,
    hx: int,
    hy: int
):<1> TabLook =
    if ieq(i, active) then
        TabLookActive()
    else if tab_is_hovered(bx, tab_w, tb_h, hx, hy) then
        TabLookHovered()
    else
        TabLookPlain()

fn draw_tab_frame_hover(
    f: !Font,
    r: !Rend,
    title: !Buf,
    bx: PxSum,
    tab_w: TabBoxW,
    tb_h: ChromeTopH,
    hx: int,
    hy: int,
    look: TabLook,
    edge: TabEdge
):<1> void = let
    val () = draw_tab_bg_and_sep(r, bx, tab_w, tb_h, look, edge)
    val title_h = arith_sub(tb_h, 8)
in
    case+ look of
    | TabLookActive() => let
            (* the active tab under the pointer also shows its close button *)
            val hovered = tab_is_hovered(bx, tab_w, tb_h, hx, hy)
            val pad_r = if hovered then 26 else 8
            val () =
                ui_draw_fitted_buf(f, r, bx, 4, tab_w, title_h, 8, pad_r, Off, title, col_white())
        in
            if hovered then
                draw_tab_close_btn(f, r, bx, tab_w, tb_h, hx, hy)
            else
                ()
        end
    | TabLookHovered() => let
            val () =
                ui_draw_fitted_buf(f, r, bx, 4, tab_w, title_h, 8, 26, Off, title, col_heading())
        in
            draw_tab_close_btn(f, r, bx, tab_w, tb_h, hx, hy)
        end
    | TabLookPlain() =>
        ui_draw_fitted_buf(f, r, bx, 4, tab_w, title_h, 8, 8, Off, title, col_muted())
end

fn tab_pane_match{i:int}(filter: int, tab_pane: !Buf, i: int(i)):<1> bool =
    if filter < 0 then
        true
    else if i < buf_len(tab_pane) then
        buf_byte_is(tab_pane, i, filter)
    else
        ieq(0, filter)
