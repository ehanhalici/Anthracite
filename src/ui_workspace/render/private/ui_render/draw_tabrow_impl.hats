staload "data_font/text/font_text_draw.sats"

(* In place: draws the tab frames of the pane, left to right. *)
fun draw_tabrow_pane_walk{n:nat} .<n>. (
    f: !Font,
    r: !Rend,
    ts: &TabList(n) >> TabList(n),
    x: int,
    box_w: int,
    active: int,
    i: int,
    filter: int,
    tab_pane: !Buf,
    hx: int,
    hy: int,
    edge: TabEdge
): void =
    case+ ts of
    | TNil() => ()
    | @TCons(doc, path, title, sc, rest) => let
            val match = tab_pane_match(filter, tab_pane, i)
            val next_x = (if match then iadd(x, box_w) else x)
            val tb_h = chrome_topbar_h(font_line_h(f))
            val look = tab_look(i, active, x, box_w, tb_h, hx, hy)
            val () =
                if match then
                    draw_tab_frame_hover(f, r, title, x, box_w, tb_h, hx, hy, look, edge)
                else
                    ()
            val () = touch_doc(doc)
            val () = (* the tab scroll field is not used while drawing frames *) seen_int(sc)
            val nxt_edge = if match then tab_edge_after(look) else edge
            val () = draw_tabrow_pane_walk(
                f,
                r,
                rest,
                next_x,
                box_w,
                active,
                iadd(i, 1),
                filter,
                tab_pane,
                hx,
                hy,
                nxt_edge
            )
            prval () = fold@(ts)
        in
            ()
        end

implement draw_tabrow_pane_hover(f, r, ts, x, avail_w, active, i, filter, tab_pane, hx, hy) = let
    val n = count_pane_tabs(ts, i, filter, tab_pane, 0)
    val box_w = tab_box_width_for_bar(avail_w, n)
    var cells = ts
    val () = draw_tabrow_pane_walk(
        f,
        r,
        cells,
        x,
        box_w,
        active,
        i,
        filter,
        tab_pane,
        hx,
        hy,
        TabEdgeBare()
    )
in
    cells
end

implement draw_tabrow_pane_w(f, r, ts, x, avail_w, active, i, filter, tab_pane) =
    draw_tabrow_pane_hover(f, r, ts, x, avail_w, active, i, filter, tab_pane, ~1, ~1)

implement draw_tabrow_pane(f, r, ts, x, active, i, filter, tab_pane) =
    draw_tabrow_pane_w(f, r, ts, x, 0, active, i, filter, tab_pane)

implement draw_tabrow(f, r, ts, x, active, i) = let
    var empty_b = buf_make(DRAW_TABROW_EMPTY_B_INITIAL_BYTES)
    val res = draw_tabrow_pane(f, r, ts, x, active, i, ~1, empty_b)
    val () = buf_free(empty_b)
in
    res
end

fun tab_hit_step(
    tab_w: int,
    x: int,
    click_x: int,
    i: int,
    out_ti: &int >> _,
    out_close: &bool >> _
): int = let
    val close_w =
        if ige(tab_w, 44) then
            24
        else
            imin(16, idiv(tab_w, 2))
    val close_x = isub(iadd(x, tab_w), close_w)
in
    if ige(click_x, x) andalso ilt(click_x, iadd(x, tab_w)) then (
        out_ti := i;
        out_close := ige(click_x, close_x);
        tab_w
    ) else
        tab_w
end

fun tab_hit_test_pane_walk{n:nat} .<n>. (
    f: !Font,
    r: !Rend,
    ts: !TabList(n),
    x: int,
    box_w: int,
    click_x: int,
    i: int,
    filter: int,
    tab_pane: !Buf,
    out_ti: &int >> _,
    out_close: &bool >> _
): void =
    case+ ts of
    | TNil() => ()
    | TCons(_, _, title, _, rest) =>
        if tab_pane_match(filter, tab_pane, i) then let
            val tab_w = tab_hit_step(box_w, x, click_x, i, out_ti, out_close)
        in
            if ige(out_ti, 0) then
                ()
            else
                tab_hit_test_pane_walk(
                    f,
                    r,
                    rest,
                    iadd(x, tab_w),
                    box_w,
                    click_x,
                    iadd(i, 1),
                    filter,
                    tab_pane,
                    out_ti,
                    out_close
                )
        end else
            tab_hit_test_pane_walk(
                f,
                r,
                rest,
                x,
                box_w,
                click_x,
                iadd(i, 1),
                filter,
                tab_pane,
                out_ti,
                out_close
            )

implement tab_hit_test_pane_w(
    f,
    r,
    ts,
    start_x,
    avail_w,
    click_x,
    filter,
    tab_pane,
    out_ti,
    out_close
) = let
    val n = count_pane_tabs(ts, 0, filter, tab_pane, 0)
    val box_w = tab_box_width_for_bar(avail_w, n)
in
    tab_hit_test_pane_walk(
        f,
        r,
        ts,
        start_x,
        box_w,
        click_x,
        0,
        filter,
        tab_pane,
        out_ti,
        out_close
    )
end

implement tab_hit_test_pane(f, r, ts, start_x, click_x, filter, tab_pane, out_ti, out_close) =
    tab_hit_test_pane_w(f, r, ts, start_x, 0, click_x, filter, tab_pane, out_ti, out_close)

implement tab_hit_test(f, r, ts, start_x, click_x, out_ti, out_close) = let
    var empty_b = buf_make(TAB_HIT_TEST_EMPTY_B_INITIAL_BYTES)
    val () = tab_hit_test_pane(f, r, ts, start_x, click_x, ~1, empty_b, out_ti, out_close)
    val () = buf_free(empty_b)
in
end

implement tab_find_at_x_w(f, r, ts, start_x, avail_w, hover_x, filter, tab_pane) = let
    var ti: int = ~1
    var close: bool = false
    val () = tab_hit_test_pane_w(f, r, ts, start_x, avail_w, hover_x, filter, tab_pane, ti, close)
    val found = airlock_int(ti)
in
    if found >= ~1 then
        found
    else let
        val () = println!("event=tab_find status=rejected reason=index_below_none index=", ti)
    in
        ~1
    end
end

implement tab_find_at_x(f, r, ts, start_x, hover_x, filter, tab_pane) =
    tab_find_at_x_w(f, r, ts, start_x, 0, hover_x, filter, tab_pane)

fun tab_hover_info_m{n:nat} .<n>. (
    f: !Font,
    r: !Rend,
    ts: !TabList(n),
    x: int,
    box_w: int,
    hover_x: int,
    i: int,
    filter: int,
    tab_pane: !Buf,
    out_ti: &int >> _,
    out_bx: &int >> _,
    out_over: &bool >> _
): void =
    case+ ts of
    | TNil() => ()
    | TCons(_, _, title, _, rest) =>
        if tab_pane_match(filter, tab_pane, i) then (
            if ige(hover_x, x) andalso ilt(hover_x, iadd(x, box_w)) then let
                val tlen = buf_len(title)
                val tw =
                    if igt(tlen, 0) then
                        font_width_buf(f, r, title, tlen)
                    else
                        0
                val close_pad = if ige(box_w, 44) then 30 else 18
                val () = (out_ti := i; out_bx := x)
            in
                out_over := igt(tw, isub(box_w, close_pad))
            end else
                tab_hover_info_m(
                    f,
                    r,
                    rest,
                    iadd(x, box_w),
                    box_w,
                    hover_x,
                    iadd(i, 1),
                    filter,
                    tab_pane,
                    out_ti,
                    out_bx,
                    out_over
                )
        ) else
            tab_hover_info_m(
                f,
                r,
                rest,
                x,
                box_w,
                hover_x,
                iadd(i, 1),
                filter,
                tab_pane,
                out_ti,
                out_bx,
                out_over
            )

implement tab_hover_info_w(
    f,
    r,
    ts,
    start_x,
    avail_w,
    hover_x,
    filter,
    tab_pane,
    out_ti,
    out_bx,
    out_over
) = let
    val n = count_pane_tabs(ts, 0, filter, tab_pane, 0)
    val box_w = tab_box_width_for_bar(avail_w, n)
in
    tab_hover_info_m(
        f,
        r,
        ts,
        start_x,
        box_w,
        hover_x,
        0,
        filter,
        tab_pane,
        out_ti,
        out_bx,
        out_over
    )
end

implement tab_hover_info(f, r, ts, start_x, hover_x, filter, tab_pane, out_ti, out_bx, out_over) =
    tab_hover_info_w(f, r, ts, start_x, 0, hover_x, filter, tab_pane, out_ti, out_bx, out_over)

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
    scratch: &Buf >> _
): int = let
    val line = doc_take_jump(doc)
in
    if ilt(line, 0) then
        scroll
    else let
        val colx = editor_colx(f, r, ox, pw)
        val width = editor_colw(f, r, ox, pw)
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
                        scratch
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
