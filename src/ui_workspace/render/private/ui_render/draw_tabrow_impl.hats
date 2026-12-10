staload "data_font/text/font_text_draw.sats"

(* The tab strip is walked from its run (tab_strip_run): the pane tabs left of the view are
   skipped without drawing, the tabs in view are drawn left to right from left - shift, and the
   walk stops at the first tab that starts at or past the view's right edge. x stays below
   right + TAB_W_MAX, a sum of screen coordinates. *)
fun draw_tab_run_walk{n:nat}{rt:int | rt <= TAB_RIGHT_MAX} .<n>. (
    f: !Font,
    r: !Rend,
    ts: &TabList(n) >> TabList(n),
    i: int,
    skip: intGte(0),
    x: PxSum,
    right: int(rt),
    box_w: TabBoxW,
    active: int,
    filter: int,
    tab_pane: !Buf,
    hx: int,
    hy: int,
    edge: TabEdge
): void =
    case+ ts of
    | TNil() => ()
    | @TCons(_, _, title, _, rest) =>
        if not(tab_pane_match(filter, tab_pane, i)) then let
            val () = draw_tab_run_walk(
                f,
                r,
                rest,
                iadd(i, 1),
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
                iadd(i, 1),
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
                iadd(i, 1),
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
fun run_hover_x(run: TabRun, hx: Px): Px =
    if hx < run.left then
        ~1
    else if hx >= run.right then
        ~1
    else
        hx

implement draw_tabrow_run(f, r, ts, run, active, filter, tab_pane, hx, hy) = let
    val left = run.left
    var cells = ts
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
fun tab_run_index_walk{n:nat} .<n>. (
    ts: !TabList(n),
    i: int,
    skip: intGte(0),
    at: intGte(0),
    filter: int,
    tab_pane: !Buf
): [r:int | r >= ~1] int(r) =
    case+ ts of
    | TNil() => ~1
    | TCons(_, _, _, _, rest) =>
        if not(tab_pane_match(filter, tab_pane, i)) then
            tab_run_index_walk(rest, iadd(i, 1), skip, at, filter, tab_pane)
        else if skip > 0 then
            tab_run_index_walk(rest, iadd(i, 1), skip - 1, at, filter, tab_pane)
        else if at > 0 then
            tab_run_index_walk(rest, iadd(i, 1), 0, at - 1, filter, tab_pane)
        else
            tab_ix(i)

(* The tab under x: its index, ~1 when x is outside the view or past the last tab. *)
fun tab_run_index(
    ts: !Tabs,
    run: TabRun,
    hit: TabHit,
    filter: int,
    tab_pane: !Buf
): [r:int | r >= ~1] int(r) = let
    val at = hit.at
in
    if at >= 0 then
        tab_run_index_walk(ts, 0, run.skip, at, filter, tab_pane)
    else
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
fun tab_title_width_walk{n:nat} .<n>. (f: !Font, r: !Rend, ts: !TabList(n), k: intGte(0)): int =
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

fun seal_cs(c: &Cache >> _, scratch: &Buf >> _): void = let
    val saved = c
    val () = c := saved
in
    (* the scratch buffer is only borrowed, the cache is untouched *)
    seen_buf(scratch)
end

fun img_fit_dims(iw: int, ih: int, mw: int, mh: int, out_w: &int >> _, out_h: &int >> _): void =
    if iw <= mw andalso ih <= mh then
        (out_w := iw; out_h := ih)
    else let
        val fit_h = imax(1, idiv(imul(ih, mw), iw))
    in
        if fit_h <= mh then
            (out_w := mw; out_h := fit_h)
        else (
            out_h := mh;
            out_w := imax(1, idiv(imul(iw, mh), ih))
        )
    end

fun draw_image_viewer_info(
    f: !Font,
    r: !Rend,
    path: !Buf,
    ox: PxSumNat,
    oy: int,
    pw: PxNat,
    ph: PxPos,
    iw: int,
    ih: int,
    scratch: &Buf >> _
): void = let
    val () = buffer_clear(scratch)
    val () = base_name(path, scratch)
    val () = buffer_append_string(scratch, " (")
    val () = buffer_append_integer(scratch, iw)
    val () = buffer_append_string(scratch, "x")
    val () = buffer_append_integer(scratch, ih)
    val () = buffer_append_string(scratch, ")")
    val slen = buf_len(scratch)
    val tw = font_width_buf(f, r, scratch, slen)
    val tx = iadd(ox, idiv(isub(pw, tw), 2))
    val ty = isub(iadd(oy, ph), 28)
in
    (* the drawn width is not needed here *)
    seen_int(font_draw_buf(f, r, tx, ty, scratch, slen, col_muted()))
end

fun draw_image_viewer_tex(
    f: !Font,
    r: !Rend,
    path: !Buf,
    ox: PxSumNat,
    oy: int,
    pw: PxNat,
    ph: PxPos,
    tex: uint,
    iw: int,
    ih: int,
    scratch: &Buf >> _
): void = let
    val mw = imax(32, arith_sub(pw, 64))
    val mh = imax(32, arith_sub(ph, 80))
    var dw: int = 0
    var dh: int = 0
    val () = img_fit_dims(iw, ih, mw, mh, dw, dh)
    val qx = iadd(ox, idiv(isub(pw, dw), 2))
    val qy = iadd(oy, idiv(isub(ph, dh), 2))
    val () = rend_quad(r, tex, ShadeRgba, qx, qy, dw, dh, 0.0, 0.0, 1.0, 1.0, col_white())
    val () = ui_draw_border(r, qx, qy, dw, dh, 1, col_line())
in
    draw_image_viewer_info(f, r, path, ox, oy, pw, ph, iw, ih, scratch)
end

fun draw_image_viewer_failed(
    f: !Font,
    r: !Rend,
    path: !Buf,
    ox: PxSumNat,
    oy: int,
    pw: PxNat,
    ph: PxPos,
    scratch: &Buf >> _
): void = let
    val p = buffer_c_string(path)
    val () = log_warn_at(
        "src/ui_workspace/render/ui_render.dats",
        1108,
        "VIEWER",
        "Gorsel yuklenemedi",
        p
    )
    val () = buffer_clear(scratch)
    val () = buffer_append_string(scratch, "Gorsel yuklenemedi: ")
    val () = base_name(path, scratch)
    val slen = buf_len(scratch)
    val tw = font_width_buf(f, r, scratch, slen)
    val tx = iadd(ox, idiv(isub(pw, tw), 2))
    val ty = iadd(oy, idiv(ph, 2))
in
    (* the drawn width is not needed here *)
    seen_int(font_draw_buf(f, r, tx, ty, scratch, slen, col_muted()))
end

implement draw_image_viewer(f, r, path, ox, oy, pw, ph, c, scratch) = let
    val () = rend_rect(r, ox, oy, pw, ph, col_bg())
    var iw: int = 0
    var ih: int = 0
    val tex = ensure_tex(c, path, r, iw, ih)
in
    if texture_is_valid(tex) andalso igt(iw, 0) andalso igt(ih, 0) then
        draw_image_viewer_tex(f, r, path, ox, oy, pw, ph, tex, iw, ih, scratch)
    (* the image bytes are a request not answered yet: the frame is drawn again with them, not a failure *)
    else if ilt(iw, 0) then
        ()
    else
        draw_image_viewer_failed(f, r, path, ox, oy, pw, ph, scratch)
end

(* The image sniff of a tab whose name does not tell: the first bytes the shell read
   (NeedHead); not an image until they are answered. *)
fun render_image_sniff(c: &Cache >> _, path: !Buf): bool =
    case+ image_by_name(path) of
    | ~Some_vt(known) => known
    | ~None_vt() => (
            case+ memo_sniff(c, path) of
            | MemoYes() => true
            | MemoNo() => false
            | MemoUnknown() => false
        )

fun draw_tab_content_ex{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    doc: !DocOf(nD1, tD1),
    path: !Buf,
    ox: PxSumNat,
    oy: int,
    pw: PxNat,
    ph: PxPos,
    sc: int,
    lh: PxNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    viewmode: ViewMode,
    shover: Toggle,
    sdrag: Toggle,
    hovy: int,
    look: EditorLook,
    out_h: &int >> _
): int =
    if is_image_path(path) orelse (ieq(doc_text_len(doc), 0) andalso render_image_sniff(c, path))
    then (
        out_h := 0;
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

(* The document line height for a pane line height lh: the face's when text is shaped. *)
fun document_line_px(f: !Font, lh: PxNat): PxSumNat =
    if font_text_active(f) then
        font_document_line_px(f, lh)
    else
        lh

fun pending_anchor_scroll{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    doc: !DocOf(nD1, tD1),
    ox: PxSumNat,
    pw: PxNat,
    ph: PxPos,
    lh: PxNat,
    vault: !Buf,
    cache: &Cache >> _,
    scroll: int,
    mode: ViewMode,
    scratch: &Buf >> _,
    cols: TextColumns
): int = let
    val line = doc_take_jump(doc)
in
    if ilt(line, 0) then
        scroll
    else let
        val colx = editor_colx(f, r, ox, pw, cols)
        val width = editor_colw(f, r, ox, pw, cols)
        val line_height = document_line_px(f, lh)
        (* Anchor the viewport on the target so a deferred document shapes the band
       around it instead of the whole file; lines above keep estimated heights. *)
        val state = work_state(cache)
        val scope: EmbedWorkScope = @{
            active = state.enabled,
            document = doc_identity(doc),
            anchorLine = line,
            scroll = arith_sub(arith_ndiv(line_height, 2), arith_ndiv(ph, 2)),
            height = ph,
            foreground = true,
            childDelta = 0,
            band = EmbedWorkVisible()
        }
        val () = work_set_scope(cache, scope)
        val raw_height = prepare_document_layout(f, doc, cache, r, vault, line_height, width, mode)
        val () = work_set_scope(cache, state.scope)
        val target_y =
            if visual_layout_refresh(f, r, doc) then let
                val pt = visual_caret_point(f, doc, colx, 0, 0, line_height, scratch)
            in
                pt.y
            end else
                doc_line_y(doc, line)
        val centered = isub(iadd(target_y, idiv(line_height, 2)), idiv(ph, 2))
    in
        if cache_memo_unanswered(cache) then let
            (* The layout was made without an answer the shell has yet to give (an embed, an image):
         the jump is kept for the frame drawn again with it. *)
            val () = doc_request_jump(doc, line)
        in
            scroll
        end else
            (* clamp: a document shorter than a line has no scroll range, and a caret less than half a pane from the top centers at 0 *)
            imin(imax(0, arith_sub(raw_height, line_height)), imax(0, centered))
    end
end

fun draw_focus_impl_walk{n:nat} .<n>. (
    f: !Font,
    r: !Rend,
    ts: &TabList(n) >> TabList(n),
    idx: int,
    ox: PxSumNat,
    oy: int,
    pw: PxNat,
    ph: PxPos,
    lh: PxNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    i: int,
    viewmode: ViewMode,
    shover: Toggle,
    sdrag: Toggle,
    hovy: int,
    look: EditorLook,
    out_h: &int >> _
): void =
    case+ ts of
    | TNil() => seal_cs(c, scratch)
    | @TCons(doc, path, title, sc, rest) => let
            val scroll =
                if ieq(i, idx) then
                    pending_anchor_scroll(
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
                        scratch,
                        look.columns
                    )
                else
                    sc
            val adjusted =
                if ieq(i, idx) then
                    draw_tab_content_ex(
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
                else
                    scroll
            val () = sc := adjusted
            val () = draw_focus_impl_walk(
                f,
                r,
                rest,
                idx,
                ox,
                oy,
                pw,
                ph,
                lh,
                vault,
                c,
                scratch,
                iadd(i, 1),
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
    i,
    viewmode,
    shover,
    sdrag,
    hovy,
    look,
    out_h
) = let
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
        i,
        viewmode,
        shover,
        sdrag,
        hovy,
        look,
        out_h
    )
in
    cells
end

implement draw_right(f, r, ts, split, idx, ox, oy, pw, ph, lh, vault, c, scratch, viewmode) =
    if is_on(split) then
        draw_focus(f, r, ts, idx, ox, oy, pw, ph, lh, vault, c, scratch, 0, viewmode)
    else let
        val () = seal_cs(c, scratch)
    in
        ts
    end

implement draw_focus(f, r, ts, idx, ox, oy, pw, ph, lh, vault, c, scratch, i, viewmode) = let
    var dummy_h: int = 0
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
        i,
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
    line: int
): int =
    if i >= nn then
        doc_line_step(d, line)
    else if ine(doc_line_of(d, doc_node_start_at(d, i)), line) then
        doc_line_step(d, line)
    else let
        prval () = doc_bounds(d)
        val below = arith_sub(doc_node_y_at(d, i), doc_line_y(d, line))
    in
        if is_kind(doc_node_kind_at(d, i), KEmbed) andalso igt(below, 0) then
            below
        else
            line_text_height(d, i + 1, nn, line)
    end

fun task_hit_height{nD1,tD1:nat}{ix:nat | ix < nD1}(d: !DocOf(nD1, tD1), i: int(ix)): int = let
    val line = doc_line_of(d, doc_node_start_at(d, i))
    val height = line_text_height(d, i, doc_node_count(d), line)
in
    idiv(height, imax(1, doc_visual_line_rows(d, line)))
end

fun node_covering_m{nD1,tD1:nat}{i:nat | i <= nD1} .<nD1-i>. (
    d: !DocOf(nD1, tD1),
    y: int,
    oy: int,
    scroll: int,
    i: int(i),
    nn: int(nD1),
    best: int
): int =
    if i < nn then let
        prval () = doc_bounds(d)
        val k = doc_node_kind_at(d, i)
    in
        if is_on(doc_node_hidden_at(d, i)) orelse (is_inline(k) andalso not(is_kind(k, KEmbed)))
        then
            node_covering_m(d, y, oy, scroll, i + 1, nn, best)
        else let
            val sy = isub(
                isub(iadd(oy, doc_node_y_at(d, i)), scroll),
                if is_kind(k, KEmbed) then 4 else 0
            )
            val h =
                if is_kind(k, KTask) then
                    task_hit_height(d, i)
                else
                    doc_node_height_at(d, i)
            val best2 =
                if igt(h, 0) andalso ige(y, sy) andalso ilt(y, iadd(sy, h)) then
                    i
                else
                    best
        in
            if (is_kind(k, KTask) orelse is_kind(k, KEmbed)) andalso ieq(best2, i) then
                i
            else
                node_covering_m(d, y, oy, scroll, i + 1, nn, best2)
        end
    end else
        best

(* The default text column, for a tab that is not there. *)
fun default_text_column(f: !Font, r: !Rend, ox: int, pw: int): TextColumn = let
    val w = editor_colw(f, r, ox, pw, TEXT_COLUMNS_DEFAULT)
in
    @{x = editor_colx_of(f, r, ox, pw, w), w = w}
end

fun tab_text_column_walk{n:nat}{k:nat} .<n>. (
    f: !Font,
    r: !Rend,
    ts: !TabList(n),
    k: int(k),
    ox: int,
    pw: int
): TextColumn =
    case+ ts of
    | TNil() => default_text_column(f, r, ox, pw)
    | TCons(doc, _, _, _, rest) =>
        if k = 0 then let
            val w = doc_text_colw(f, r, doc, ox, pw)
        in
            @{x = editor_colx_of(f, r, ox, pw, w), w = w}
        end else
            tab_text_column_walk(f, r, rest, k - 1, ox, pw)

implement tab_text_column(f, r, ts, idx, ox, pw) = let
    val k = tab_ix(idx)
in
    if k >= 0 then
        tab_text_column_walk(f, r, ts, k, ox, pw)
    else
        default_text_column(f, r, ox, pw)
end
