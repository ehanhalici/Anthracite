staload "data_font/text/font_text_draw.sats"

(* The tab strip is walked from its run (tab_strip_run): the pane tabs left of the view are
   skipped without drawing, the tabs in view are drawn left to right from left - shift, and the
   walk stops at the first tab that starts at or past the view's right edge. x stays below
   right + TAB_W_MAX, a sum of screen coordinates. *)
fun draw_tab_run_walk{n,i:nat | i + n <= TABS_MAX}{rt:int | rt <= TAB_RIGHT_MAX} .<n>. (
    f: !Font,
    r: !Rend,
    ts: &TabList(n) >> TabList(n),
    i: int(i),
    skip: intGte(0),
    x: PxSum,
    right: int(rt),
    box_w: TabBoxW,
    active: TabIx,
    filter: PaneFilter,
    tab_pane: !Buf,
    hx: Px,
    hy: PxSum,
    edge: TabEdge
):<1> void =
    case+ ts of
    | TNil() => ()
    | @TCons(_, _, title, _, rest) =>
        if not(tab_pane_match(filter, tab_pane, i)) then let
            val () = draw_tab_run_walk(
                f,
                r,
                rest,
                i + 1,
                skip,
                x,
                right,
                box_w,
                active,
                filter,
                tab_pane,
                hx,
                hy,
                edge
            )
            prval () = fold@(ts)
        in
            ()
        end else if skip > 0 then let
            val () = draw_tab_run_walk(
                f,
                r,
                rest,
                i + 1,
                skip - 1,
                x,
                right,
                box_w,
                active,
                filter,
                tab_pane,
                hx,
                hy,
                edge
            )
            prval () = fold@(ts)
        in
            ()
        end else if x >= right then let
            prval () = fold@(ts)
        in
            ()
        end else let
            val tb_h = chrome_topbar_h(font_line_h(f))
            val look = tab_look(i, active, x, box_w, tb_h, hx, hy)
            val () = draw_tab_frame_hover(f, r, title, x, box_w, tb_h, hx, hy, look, edge)
            val () = draw_tab_run_walk(
                f,
                r,
                rest,
                i + 1,
                0,
                x + box_w,
                right,
                box_w,
                active,
                filter,
                tab_pane,
                hx,
                hy,
                tab_edge_after(look)
            )
            prval () = fold@(ts)
        in
            ()
        end

(* A pointer outside the view is over no tab (a tab partly left of the view lies under the
   back arrow there). *)
fn run_hover_x(run: TabRun, hx: Px):<> Px =
    if hx < run.left then
        ~1
    else if hx >= run.right then
        ~1
    else
        hx

implement draw_tabrow_run(f, r, ts, run, active, filter, tab_pane, hx, hy) = let
    val left = run.left
    var cells = ts
    val () = tabs_bounded(cells)
    val () = draw_tab_run_walk(
        f,
        r,
        cells,
        0,
        run.skip,
        left - run.shift,
        run.right,
        run.w,
        active,
        filter,
        tab_pane,
        run_hover_x(run, hx),
        hy,
        TabEdgeBare()
    )
in
    cells
end

(* The index of the pane tab at walk place `at` after the skip pane tabs left of the view; ~1
   when the list ends before it. *)
fun tab_run_index_walk{n,i:nat | i + n <= TABS_MAX} .<n>. (
    ts: !TabList(n),
    i: int(i),
    skip: intGte(0),
    at: intGte(0),
    filter: PaneFilter,
    tab_pane: !Buf
):<1> [r:int | r >= ~1] int(r) =
    case+ ts of
    | TNil() => ~1
    | TCons(_, _, _, _, rest) =>
        if not(tab_pane_match(filter, tab_pane, i)) then
            tab_run_index_walk(rest, i + 1, skip, at, filter, tab_pane)
        else if skip > 0 then
            tab_run_index_walk(rest, i + 1, skip - 1, at, filter, tab_pane)
        else if at > 0 then
            tab_run_index_walk(rest, i + 1, 0, at - 1, filter, tab_pane)
        else
            i

(* The tab under x: its index, ~1 when x is outside the view or past the last tab. *)
fn tab_run_index(
    ts: !Tabs,
    run: TabRun,
    hit: TabHit,
    filter: PaneFilter,
    tab_pane: !Buf
):<1> [r:int | r >= ~1] int(r) = let
    val at = hit.at
in
    if at >= 0 then let
        val () = tabs_bounded(ts)
    in
        tab_run_index_walk(ts, 0, run.skip, at, filter, tab_pane)
    end else
        ~1
end

implement tab_hit_run(ts, run, x, filter, tab_pane, out_ti, out_close) = let
    val hit = tab_run_hit(run, x)
    val ti = tab_run_index(ts, run, hit, filter, tab_pane)
in
    if ti >= 0 then
        (out_ti := ti; out_close := hit.close)
    else
        ()
end

implement tab_find_at_run(ts, run, x, filter, tab_pane) =
    tab_run_index(ts, run, tab_run_hit(run, x), filter, tab_pane)

(* The title of tab k (an index into the list) measured; 0 past the list (no title). *)
fun tab_title_width_walk{n:nat} .<n>. (
    f: !Font,
    r: !Rend,
    ts: !TabList(n),
    k: intGte(0)
):<1> PxNat =
    case+ ts of
    | TNil() => 0
    | TCons(_, _, title, _, rest) =>
        if k > 0 then
            tab_title_width_walk(f, r, rest, k - 1)
        else let
            val tlen = buf_len(title)
        in
            if tlen > 0 then
                font_width_buf(f, r, title, tlen)
            else
                0
        end

(* The close button takes the last 30 pixels of a hovered tab's title room. *)
implement tab_hover_run(f, r, ts, run, x, filter, tab_pane, out_ti, out_bx, out_over) = let
    val hit = tab_run_hit(run, x)
    val ti = tab_run_index(ts, run, hit, filter, tab_pane)
in
    if ti >= 0 then let
        val tw = tab_title_width_walk(f, r, ts, ti)
        val () = (out_ti := ti; out_bx := hit.x)
    in
        out_over := tw > run.w - 30
    end else
        ()
end

(* A loaded image iw by ih in a room mw by mh: as it is when it fits, else the room's width or
   height with the other side keeping its aspect. *)
fn img_fit_dims{iw,ih:pos | iw <= IMAGE_SIDE_MAX; ih <= IMAGE_SIDE_MAX}(
    iw: int(iw),
    ih: int(ih),
    mw: PxPos,
    mh: PxPos
):<> ImageBoxSize =
    if iw <= mw andalso ih <= mh then
        @{w = iw, h = ih}
    else let
        val fit_h = max(1, image_scaled(ih, mw, iw))
    in
        if fit_h <= mh then
            @{w = mw, h = fit_h}
        else
            @{w = max(1, image_scaled(iw, mh, ih)), h = mh}
    end

fn draw_image_viewer_info(
    f: !Font,
    r: !Rend,
    path: !Buf,
    ox: PxSumNat,
    oy: WindowY,
    pw: PxNat,
    ph: PxPos,
    iw: ImagePx,
    ih: ImagePx,
    scratch: &Buf >> _
):<1> void = let
    val () = buffer_clear(scratch)
    val () = base_name(path, scratch)
    val () = buffer_append_string(scratch, " (")
    val () = buffer_append_integer(scratch, iw)
    val () = buffer_append_string(scratch, "x")
    val () = buffer_append_integer(scratch, ih)
    val () = buffer_append_string(scratch, ")")
    val slen = buf_len(scratch)
    val tw = font_width_buf(f, r, scratch, slen)
    val tx = ox + px_half(pw - tw)
    val ty = oy + (ph - 28)
in
    (* the drawn width is not needed here *)
    seen_int(font_draw_buf(f, r, tx, ty, scratch, slen, col_muted()))
end

fn draw_image_viewer_tex{iw,ih:pos | iw <= IMAGE_SIDE_MAX; ih <= IMAGE_SIDE_MAX}(
    f: !Font,
    r: !Rend,
    path: !Buf,
    ox: PxSumNat,
    oy: WindowY,
    pw: PxNat,
    ph: PxPos,
    tex: Tex,
    iw: int(iw),
    ih: int(ih),
    scratch: &Buf >> _
):<1> void = let
    val fitted = img_fit_dims(iw, ih, max(32, pw - 64), max(32, ph - 80))
    val @(dw, dh) = @(fitted.w, fitted.h)
    val qx = ox + px_half(pw - dw)
    val qy = oy + px_half(ph - dh)
    val () = rend_quad(r, tex, ShadeRgba, qx, qy, dw, dh, 0.0, 0.0, 1.0, 1.0, col_white())
    val () = ui_draw_border(r, qx, qy, dw, dh, 1, col_line())
in
    draw_image_viewer_info(f, r, path, ox, oy, pw, ph, iw, ih, scratch)
end

fn draw_image_viewer_failed(
    f: !Font,
    r: !Rend,
    path: !Buf,
    ox: PxSumNat,
    oy: WindowY,
    pw: PxNat,
    ph: PxPos,
    c: &Cache >> _,
    scratch: &Buf >> _
):<1> void = let
    val () = cache_report(c, ReportViewerFailed(buffer_clone(path)))
    val () = buffer_clear(scratch)
    val () = buffer_append_string(scratch, "Gorsel yuklenemedi: ")
    val () = base_name(path, scratch)
    val slen = buf_len(scratch)
    val tw = font_width_buf(f, r, scratch, slen)
    val tx = ox + px_half(pw - tw)
    val ty = oy + px_half(ph)
in
    (* the drawn width is not needed here *)
    seen_int(font_draw_buf(f, r, tx, ty, scratch, slen, col_muted()))
end

implement draw_image_viewer(f, r, path, ox, oy, pw, ph, c, scratch) = let
    val () = rend_rect(r, ox, oy, pw, ph, col_bg())
    var iw: ImagePx = 0
    var ih: ImagePx = 0
    val tex = ensure_tex(c, path, r, iw, ih)
    val @(wide, high) = @(iw, ih)
in
    (* the image bytes are a request not answered yet: the frame is drawn again with them, not a failure *)
    if wide < 0 then
        ()
    else if min(wide, high) > 0 then (
        if not(tex_is_none(tex)) then
            draw_image_viewer_tex(f, r, path, ox, oy, pw, ph, tex, wide, high, scratch)
        else
            draw_image_viewer_failed(f, r, path, ox, oy, pw, ph, c, scratch)
    ) else
        draw_image_viewer_failed(f, r, path, ox, oy, pw, ph, c, scratch)
end

(* The image sniff of a tab whose name does not tell: the first bytes the shell read
   (NeedHead); not an image until they are answered. *)
fn render_image_sniff(c: &Cache >> _, path: !Buf):<1> bool =
    case+ image_by_name(path) of
    | ~Some_vt(known) => known
    | ~None_vt() =>
        case+ memo_sniff(c, path) of
        | MemoYes() => true
        | MemoNo() => false
        | MemoUnknown() => false

fn draw_tab_content_ex{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    doc: !DocOf(nD1, tD1),
    path: !Buf,
    ox: PxSumNat,
    oy: WindowY,
    pw: PxNat,
    ph: PxPos,
    sc: DocY,
    lh: PxNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    viewmode: ViewMode,
    shover: Toggle,
    sdrag: Toggle,
    hovy: PxSum,
    look: EditorLook,
    out_h: &DocY >> _
):<1> DocY =
    if is_image_path(path) orelse (doc_text_len(doc) = 0 andalso render_image_sniff(c, path)) then (
        out_h := 0LL;
        draw_image_viewer(f, r, path, ox, oy, pw, ph, c, scratch);
        sc
    ) else
        draw_document_scrolled_ex(
            f,
            r,
            doc,
            ox,
            oy,
            pw,
            ph,
            sc,
            lh,
            vault,
            c,
            scratch,
            viewmode,
            shover,
            sdrag,
            hovy,
            look,
            out_h
        )

(* A view restored at a line starts there: the lines around it are laid out first, as below, and those above it keep the
   heights they were given. *)
fn pending_place_scroll{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    doc: !DocOf(nD1, tD1),
    ox: PxSumNat,
    pw: PxNat,
    ph: PxPos,
    lh: PxNat,
    vault: !Buf,
    cache: &Cache >> _,
    within: DocY,
    mode: ViewMode,
    cols: TextColumns
):<1> DocY = let
    val line = doc_take_place(doc)
in
    if line < 0 then
        within
    else let
        val width = editor_colw(f, r, ox, pw, @{view = mode, columns = cols})
        val line_height = font_pane_document_line_px(f, lh)
        val state = work_state(cache)
        val scope: EmbedWorkScope = @{
            active = state.enabled,
            document = doc_identity(doc),
            (* clamp: the note may have lost lines since; the last one is shown then *)
            anchorLine = min(line, doc_nlines(doc)),
            scroll = within,
            height = ph,
            foreground = true,
            childDelta = 0,
            band = EmbedWorkVisible()
        }
        val () = work_set_scope(cache, scope)
        val height = prepare_document_layout(f, doc, cache, r, vault, line_height, width, mode)
        val () = work_set_scope(cache, state.scope)
        val last = max(0, doc_nlines(doc) - 1)
    in
        follow_clamp(doc_line_top(doc, min(line, last)) + within, height, line_height)
    end
end

fn pending_anchor_scroll{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    doc: !DocOf(nD1, tD1),
    ox: PxSumNat,
    pw: PxNat,
    ph: PxPos,
    lh: PxNat,
    vault: !Buf,
    cache: &Cache >> _,
    scroll: DocY,
    mode: ViewMode,
    cols: TextColumns
):<1> DocY = let
    val line = doc_take_jump(doc)
in
    if line < 0 then
        scroll
    else let
        val width = editor_colw(f, r, ox, pw, @{view = mode, columns = cols})
        val line_height = font_pane_document_line_px(f, lh)
        (* Anchor the viewport on the target so a deferred document shapes the band
       around it instead of the whole file; lines above keep estimated heights. *)
        val state = work_state(cache)
        val scope: EmbedWorkScope = @{
            active = state.enabled,
            document = doc_identity(doc),
            (* clamp: a line past the table is the line count, whose geometry reads 0 *)
            anchorLine = min(line, doc_nlines(doc)),
            scroll = llint_of_int(arith_ndiv(line_height, 2)) - llint_of_int(arith_ndiv(ph, 2)),
            height = ph,
            foreground = true,
            childDelta = 0,
            band = EmbedWorkVisible()
        }
        val () = work_set_scope(cache, scope)
        val raw_height = prepare_document_layout(f, doc, cache, r, vault, line_height, width, mode)
        val () = work_set_scope(cache, state.scope)
        val target_y = (
            if visual_layout_refresh(f, r, doc) then let
                val row = visual_caret_row(doc)
            in
                row.y
            end else
                doc_line_top(doc, line)
        ): DocY
        val centered =
            target_y + llint_of_int(arith_ndiv(line_height, 2)) - llint_of_int(arith_ndiv(ph, 2))
    in
        if cache_memo_unanswered(cache) then let
            (* The layout was made without an answer the shell has yet to give (an embed, an image):
         the jump is kept for the frame drawn again with it. *)
            val () = doc_request_jump(doc, line)
        in
            scroll
        end else
            (* a caret less than half a pane from the top centers at 0 *)
            follow_clamp(centered, raw_height, line_height)
    end
end

(* In place: draws tab k, counted down along the list, at its scroll (nothing past the end). *)
fun draw_focus_impl_walk{n,k:nat} .<n>. (
    f: !Font,
    r: !Rend,
    ts: &TabList(n) >> TabList(n),
    k: int(k),
    ox: PxSumNat,
    oy: WindowY,
    pw: PxNat,
    ph: PxPos,
    lh: PxNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    viewmode: ViewMode,
    shover: Toggle,
    sdrag: Toggle,
    hovy: PxSum,
    look: EditorLook,
    out_h: &DocY >> _
):<1> void =
    case+ ts of
    | TNil() => ()
    | @TCons(doc, path, title, sc, rest) =>
        if k > 0 then let
            val () = draw_focus_impl_walk(
                f,
                r,
                rest,
                k - 1,
                ox,
                oy,
                pw,
                ph,
                lh,
                vault,
                c,
                scratch,
                viewmode,
                shover,
                sdrag,
                hovy,
                look,
                out_h
            )
            prval () = fold@(ts)
        in
            ()
        end else let
            val start = pending_place_scroll(
                f,
                r,
                doc,
                ox,
                pw,
                ph,
                lh,
                vault,
                c,
                sc,
                viewmode,
                look.columns
            )
            val scroll = pending_anchor_scroll(
                f,
                r,
                doc,
                ox,
                pw,
                ph,
                lh,
                vault,
                c,
                start,
                viewmode,
                look.columns
            )
            val () =
                sc := draw_tab_content_ex(
                    f,
                    r,
                    doc,
                    path,
                    ox,
                    oy,
                    pw,
                    ph,
                    scroll,
                    lh,
                    vault,
                    c,
                    scratch,
                    viewmode,
                    shover,
                    sdrag,
                    hovy,
                    look,
                    out_h
                )
            prval () = fold@(ts)
        in
            ()
        end

(* A negative idx names no tab: nothing is drawn, as past the end. *)
implement draw_focus_pane(
    f,
    r,
    ts,
    idx,
    ox,
    oy,
    pw,
    ph,
    lh,
    vault,
    c,
    scratch,
    viewmode,
    shover,
    sdrag,
    hovy,
    look,
    out_h
) =
    if idx >= 0 then let
        var cells = ts
        val () = draw_focus_impl_walk(
            f,
            r,
            cells,
            idx,
            ox,
            oy,
            pw,
            ph,
            lh,
            vault,
            c,
            scratch,
            viewmode,
            shover,
            sdrag,
            hovy,
            look,
            out_h
        )
    in
        cells
    end else
        ts

implement draw_focus(f, r, ts, idx, ox, oy, pw, ph, lh, vault, c, scratch, viewmode) = let
    var dummy_h: DocY = 0LL
in
    draw_focus_pane(
        f,
        r,
        ts,
        idx,
        ox,
        oy,
        pw,
        ph,
        lh,
        vault,
        c,
        scratch,
        viewmode,
        Off,
        Off,
        ~1,
        editor_look_default(),
        dummy_h
    )
end

(* The height of the text rows of a line: its step, or less when an embed below the text takes
   the rest. i is a node of that line. *)
fun line_text_height{nD1,tD1:nat}{i:nat | i <= nD1} .<nD1-i>. (
    d: !DocOf(nD1, tD1),
    i: int(i),
    nn: int(nD1),
    line: DocLine
):<1> WindowH =
    if i >= nn then
        docpx_height(doc_line_extent(d, line))
    else if doc_line_of(d, doc_node_start_at(d, i)) <> line then
        docpx_height(doc_line_extent(d, line))
    else let
        prval () = doc_bounds(d)
        val below = docpx_offset(doc_node_top_at(d, i), doc_line_top(d, line))
    in
        if below <= 0 then
            line_text_height(d, i + 1, nn, line)
        else if is_kind(doc_node_kind_at(d, i), KEmbed) then
            below
        else
            line_text_height(d, i + 1, nn, line)
    end

fn task_hit_height{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix)
):<1> WindowH = let
    val line = doc_line_of(d, doc_node_start_at(d, i))
    val height = line_text_height(d, i, doc_node_count(d), line)
in
    quotient(height, max(1, doc_visual_line_rows(d, line)))
end

(* Whether node i is a widget of the line laid out as its source alone: it keeps the height it was
   measured at, and is not drawn. *)
fn widget_folded{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    edited: RawFirst
):<1> bool =
    if edited < 0 then
        false
    else if is_kind(k, KEmbed) orelse is_kind(k, KImage) orelse is_kind(k, KMathb) then
        doc_line_of(d, doc_node_start_at(d, i)) = edited
    else
        false

fun node_covering_m{nD1,tD1:nat}{i:nat | i <= nD1} .<nD1-i>. (
    d: !DocOf(nD1, tD1),
    edited: RawFirst,
    y: PointY,
    oy: WindowY,
    scroll: DocYD,
    i: int(i),
    nn: int(nD1),
    best: NodeRefOf(nD1)
):<1> NodeRefOf(nD1) =
    if i < nn then let
        prval () = doc_bounds(d)
        val k = doc_node_kind_at(d, i)
    in
        if is_on(doc_node_hidden_at(d, i))
            orelse (is_inline(k) andalso not(is_kind(k, KEmbed)))
            orelse widget_folded(d, i, k, edited)
        then
            node_covering_m(d, edited, y, oy, scroll, i + 1, nn, best)
        else let
            val top = docpx_window(oy, doc_node_top_at(d, i), scroll)
            val sy = (if is_kind(k, KEmbed) then top - 4 else top): [v:int |
                ~WINDOW_Y_MAX - 4 <= v;
                v <= WINDOW_Y_MAX
            ] int(v)
            val h = (
                if is_kind(k, KTask) then
                    task_hit_height(d, i)
                else
                    docpx_height(doc_node_extent_at(d, i))
            ): WindowH
            val best2 = (
                if h > 0 andalso y >= sy andalso y <= sy + (h - 1) then
                    i
                else
                    best
            ): NodeRefOf(nD1)
        in
            if (is_kind(k, KTask) orelse is_kind(k, KEmbed)) andalso best2 = i then
                i
            else
                node_covering_m(d, edited, y, oy, scroll, i + 1, nn, best2)
        end
    end else
        best

(* The text column of a page shown as look. *)
fn page_text_column(f: !Font, r: !Rend, ox: PxSumNat, pw: Px, look: PageLook):<1> TextColumn =
    @{x = editor_colx(f, r, ox, pw, look), w = editor_colw(f, r, ox, pw, look)}

(* Whether a document was last laid out in the view. *)
fn laid_in_view{nD1,tD1:nat}(d: !DocOf(nD1, tD1), view: ViewMode):<1> bool =
    doc_visual_width(d) > 0 andalso is_view_read(doc_laid_view(d)) = is_view_read(view)

fun tab_text_column_walk{n:nat}{k:nat} .<n>. (
    f: !Font,
    r: !Rend,
    ts: !TabList(n),
    k: int(k),
    ox: PxSumNat,
    pw: Px,
    look: PageLook
):<1> TextColumn =
    case+ ts of
    | TNil() => page_text_column(f, r, ox, pw, look)
    | TCons(doc, _, _, _, rest) =>
        if k > 0 then
            tab_text_column_walk(f, r, rest, k - 1, ox, pw, look)
        else if laid_in_view(doc, look.view) then
            @{x = doc_text_colx(f, r, doc, ox, pw), w = doc_text_colw(f, r, doc, ox, pw)}
        else
            page_text_column(f, r, ox, pw, look)

implement tab_text_column(f, r, ts, idx, ox, pw, look) =
    if idx >= 0 then
        tab_text_column_walk(f, r, ts, idx, ox, pw, look)
    else
        page_text_column(f, r, ox, pw, look)
