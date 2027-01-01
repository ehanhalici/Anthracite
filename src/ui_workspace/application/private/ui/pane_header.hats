staload "data_font/text/font_text_draw.sats"

fun app_take_tab_hists(s: &App_record >> _): TabHistList = let
    val hl = s.tab_hists
    val () = s.tab_hists := THNil()
in
    hl
end

fun app_put_tab_hists(s: &App_record >> _, hl: TabHistList): void = let
    val ph = s.tab_hists
    val () = s.tab_hists := hl
in
    tab_hist_free(ph)
end

fun app_sync_tab_hists(s: &App_record >> _, ts: !Tabs): void = let
    val hl = app_take_tab_hists(s)
in
    app_put_tab_hists(s, tab_hist_sync(hl, ts))
end

fun app_drop_tab_hist(s: &App_record >> _, idx: TabIx): void = let
    val hl = app_take_tab_hists(s)
in
    app_put_tab_hists(s, tab_hist_drop(hl, idx))
end

fun app_move_tab_hist(s: &App_record >> _, from_i: TabIx, to_i: TabIx): void = let
    val hl = app_take_tab_hists(s)
in
    app_put_tab_hists(s, tab_hist_move(hl, from_i, to_i))
end

fun app_clone_tab_hist(s: &App_record >> _, idx: TabIx): void = let
    val hl = app_take_tab_hists(s)
in
    app_put_tab_hists(s, tab_hist_clone(hl, idx))
end

fun app_rename_tab_hists(s: &App_record >> _, old_p: !Buf, new_p: !Buf): void = let
    val hl = app_take_tab_hists(s)
in
    app_put_tab_hists(s, tab_hist_rename_prefix(hl, old_p, new_p))
end

fun validate_pane_left(s: &App_record >> _, n: TabCount): void = let
    val act_ok = s.active >= 0 andalso s.active < n andalso tab_pane_at(s.tab_pane, s.active) = 0
in
    if not(act_ok) then let
        val f_left = tab_pane_find_first(s.tab_pane, 0)
        val () = if f_left >= 0 then s.active := f_left else ()
    in
    end else
        ()
end

fun validate_pane_right(s: &App_record >> _, n: TabCount): void = let
    val right_ok = s.righti >= 0 andalso s.righti < n andalso tab_pane_at(s.tab_pane, s.righti) = 1
in
    if not(right_ok) then let
        val f_right = tab_pane_find_first(s.tab_pane, 1)
        val () = if f_right >= 0 then s.righti := f_right else ()
    in
    end else
        ()
end

fun validate_panes_len(s: &App_record >> _, n: TabCount): void = let
    val () =
        if buf_len(s.tab_pane) < n then
            sync_tab_pane(s.tab_pane, n)
        else
            ()
    val has_right = tab_pane_has(s.tab_pane, 1)
    val has_left = tab_pane_has(s.tab_pane, 0)
in
    if is_on(s.split) then (
        if not(has_right) orelse not(has_left) then (
            s.split := Off;
            s.focus := Off;
            tab_pane_fill_all(s.tab_pane, n, 0)
        ) else (
            validate_pane_left(s, n);
            validate_pane_right(s, n)
        )
    ) else
        ()
end

(* b[i] := b[i + 1] for `left` positions; i + left + 1 <= c proves both accesses. *)
fun tab_pane_shift_down{c,k,i:nat | i + k + 1 <= c; c <= SZ_MAX} .<k>. (
    b: !BufN(c),
    i: int(i),
    left: int(k)
): void =
    if left = 0 then
        ()
    else let
        val () = bufn_set(b, i, bufn_get(b, i + 1))
    in
        tab_pane_shift_down(b, i + 1, left - 1)
    end

(* The shifted range [i, len) lies inside the table: bufn_len is bounded by the
   capacity (a static index). *)
fun tab_pane_shift_span{c,a:nat | c <= SZ_MAX}(b: !BufN(c), a: int(a)): void = let
    val [l:int] l = bufn_len(b)
in
    if a < l - 1 then
        tab_pane_shift_down(b, a, l - 1 - a)
    else
        ()
end

fun tab_pane_del_at(b: &Buf >> _, t: TabIx): void = let
    val n = buf_len(b)
in
    if t < 0 then
        ()
    else if t >= n then
        ()
    else let
        val () = buf_index_var(b)
        val () = tab_pane_shift_span(b, t)
        val () = buf_unindex_var(b)
        val () = buf_truncate(b, n - 1)
    in
    end
end

(* Where the tab at index i is once the tab at ti is gone and n are left; the one before it when i
   was the last. *)
fun tab_index_after(i: TabIx, ti: TabIx, n: TabCount): TabIx = let
    val moved = (if i > ti then arith_sub(i, 1) else i): TabIx
in
    if moved < 0 orelse n = 0 then
        0
    else if moved >= n then
        arith_sub(n, 1)
    else
        moved
end

(* The tab at ti is gone and n are left: its pane and its history go with it. *)
fun tab_forget(s: &App_record >> _, ti: TabIx, n: TabCount): void = let
    val () = tab_pane_del_at(s.tab_pane, ti)
    val () = app_drop_tab_hist(s, ti)
    val () = s.active := tab_index_after(s.active, ti, n)
in
    s.righti := tab_index_after(s.righti, ti, n)
end

(* The tab at ti was closed; a pane left without tabs ends the split. *)
fun tab_closed(pf: !Ingress | s: &App_record >> _, ts: !Tabs, ti: TabIx): void = let
    val n = tabs_len(ts)
    val () = tab_forget(s, ti, n)
    val () = validate_panes_len(s, n)
in
    save_app_session(pf | s)
end

(* Tabs 0 and 1 of the pane table sit in panes 0 and 1; the table holds both bytes (static index). *)
fun mark_split_in{c:nat}(tp: &BufN(c) >> BufN(c2)): #[c2:nat] void = let
    val () = bufn_reserve(tp, 2)
    val () = bufn_set(tp, 0, 0)
in
    bufn_set(tp, 1, 1)
end

fun mark_split_panes(tp: &Buf >> _): void = let
    val () = buf_index_var(tp)
    val () = mark_split_in(tp)
in
    buf_unindex_var(tp)
end

fun split_pane_single(pf: !Ingress | s: &App_record >> _): void = let
    val ts = s.tabs
    val () = s.tabs := TNil()
    val ts2 = app_tabs_put(tabs_clone_tab(ts, 0))
    val ph = s.tabs
    val () = s.tabs := ts2
    val () = pending_work_publish(tabs_free(ph))
    val () = app_clone_tab_hist(s, 0)
    val () = buf_extend(s.tab_pane, 2)
    val () = mark_split_panes(s.tab_pane)
    val () = s.active := 0
    val () = s.righti := 1
    val () = s.split := On
    val () = s.focus := On
    val () = s.cursor_pane := 1
    val () = validate_panes_len(s, 2)
in
    save_app_session(pf | s)
end

fun split_pane_multi(pf: !Ingress | s: &App_record >> _, ti: TabIx): void = let
    val n = tabs_len(s.tabs)
    val () = tab_pane_init_split(s.tab_pane, n, ti)
    val () = s.split := On
    val () = s.righti := ti
    val () = s.focus := On
    val () = s.cursor_pane := 1
    val () =
        if s.active = ti then let
            val nxt = tab_pane_find_first(s.tab_pane, 0)
            val () = if nxt >= 0 then s.active := nxt else ()
        in
        end else
            ()
    val () = validate_panes_len(s, n)
in
    save_app_session(pf | s)
end

fun toggle_split_pane(pf: !Ingress | s: &App_record >> _): void = let
    val n = tabs_len(s.tabs)
in
    if is_on(s.split) then let
        val () =
            if is_on(s.focus) andalso s.righti >= 0 andalso s.righti < n then
                s.active := s.righti
            else
                ()
        val () = tab_pane_fill_all(s.tab_pane, n, 0)
        val () = s.split := Off
        val () = s.focus := Off
        val () = s.cursor_pane := 0
    in
        save_app_session(pf | s)
    end else if n <= 1 then
        split_pane_single(pf | s)
    else let
        val tgt = if s.active > 0 then 0 else 1
    in
        split_pane_multi(pf | s, tgt)
    end
end

fun nav_arrow_sz(hdr_h: ChromeHdrH): PxNat =
    min(
        max(UI_BREADCRUMB_ARROW_SIZE_PIXELS, arith_sub(hdr_h, 10)),
        max(UI_BREADCRUMB_ARROW_SIZE_PIXELS, arith_ndiv(hdr_h, 2))
    )

fun nav_btn_w(hdr_h: ChromeHdrH): [w:nat | w <= PX_MAX + PX_MAX] int(w) =
    max(UI_BREADCRUMB_BTN_WIDTH, arith_add(nav_arrow_sz(hdr_h), 14))

fun nav_btn_x_back(ox: PxSumNat): ColumnX = arith_add(ox, 8)

fun nav_btn_x_fwd(ox: PxSumNat, hdr_h: ChromeHdrH): [x:nat | x <= PX_SUM_MAX + 3 * PX_MAX] int(x) =
    arith_add(ox, arith_add(8, arith_add(nav_btn_w(hdr_h), UI_BREADCRUMB_BTN_GAP)))

fun crumb_start_x(ox: PxSumNat, hdr_h: ChromeHdrH): ColumnX =
    arith_add(nav_btn_x_fwd(ox, hdr_h), arith_add(nav_btn_w(hdr_h), 10))

fun vault_trimmed_len(vault: !Buf): [m:nat | m <= SZ_MAX] int(m) = let
    val n = buf_len(vault)
in
    if n <= 1 then
        n
    else if buf_byte_is(vault, arith_sub(n, 1), CHAR_SLASH) then
        arith_sub(n, 1)
    else
        n
end

(* The path relative to the vault (the whole path when it lies outside), with
   its extension kept: the file name as the tree row names it. *)
fun pane_rel_file(vault: !Buf, path: !Buf, dst: &Buf >> _): void = let
    val () = buffer_clear(dst)
    val vlen = vault_trimmed_len(vault)
    val plen = buf_len(path)
    val () =
        if vlen > 0
            andalso plen > arith_add(vlen, 1)
            andalso buf_byte_is(path, vlen, CHAR_SLASH)
            andalso buf_range_eq(path, 0, vault, 0, vlen)
        then
            buffer_append_rest(dst, path, arith_add(vlen, 1))
        else if plen > 0 then
            buffer_append_all(dst, path)
        else
            ()
in
end

fun pane_rel_path(vault: !Buf, path: !Buf, dst: &Buf >> _): void = let
    val () = pane_rel_file(vault, path, dst)
in
    strip_md_ext(dst)
end

fun crumb_leading_offset{n:nat}(rel: !Buf, n: int(n)): [l:nat | l <= n] int(l) =
    if n = 0 then
        0
    else if buf_byte_is(rel, 0, CHAR_SLASH) then
        1
    else
        0

(* The end of the segment of b[i, n) that starts at i: its first slash, or n. *)
fun next_slash{i,n:nat | i <= n}(
    b: !Buf,
    i: int(i),
    n: int(n)
): [e:int | i <= e; e <= n] int(e) = let
    val r = buf_find_byte(b, i, n, CHAR_SLASH)
in
    if r >= 0 then r else n
end

fun crumb_seg_width{i,e:nat | i <= e}(
    f: !Font,
    r: !Rend,
    rel: !Buf,
    i: int(i),
    sl: int(e)
): PxNat = let
    val slen = arith_sub(sl, i)
in
    if slen = 0 then
        0
    else let
        var seg = buf_make(max(4, slen))
        val () = text_slice(rel, i, sl, seg)
        val w = font_width_buf(f, r, seg, slen)
        val () = buf_free(seg)
    in
        w
    end
end

(* Segment walks over rel[i, n): each step moves i past the slash that ends its segment, so
   the bytes left (n - i) are the measure; the last segment (no slash after it) ends the walk. *)
fun draw_crumb_segs_m{i,n:nat | i <= n; n <= SZ_MAX} .<n-i>. (
    f: !Font,
    r: !Rend,
    rel: !Buf,
    i: int(i),
    n: int(n),
    cur_x: PenPos,
    ty: PxSum,
    tb_h: ChromeTopH,
    doc_top: PxSumNat,
    hx: Px,
    hy: PxSum
): void =
    if i >= n then
        ()
    else let
        val sl = next_slash(rel, i, n)
        val slen = arith_sub(sl, i)
        val sw = crumb_seg_width(f, r, rel, i, sl)
        val is_last = sl >= n
        val hov = hy >= tb_h andalso hy < doc_top andalso hx >= cur_x andalso hx < cur_x + sw
        val col =
            if hov then
                col_accent()
            else if is_last then
                col_heading()
            else
                col_muted()
        val adv = (
            if slen > 0 then
                font_draw_at(f, r, cur_x, ty, rel, i, slen, col)
            else
                0
        ): PxNat
        val () =
            if hov then
                rend_rect(r, cur_x, ty + font_line_h(f), sw, 1, col_accent())
            else
                ()
        val sep_x = pen_of(cur_x + adv)
    in
        if sl < n then let
            val sep_adv = font_draw(f, r, sep_x, ty, c_str_ptr(" / "), 3, col_muted())
        in
            draw_crumb_segs_m(
                f,
                r,
                rel,
                arith_add(sl, 1),
                n,
                pen_of(sep_x + sep_adv),
                ty,
                tb_h,
                doc_top,
                hx,
                hy
            )
        end else
            ()
    end

fun draw_pane_nav_buttons(
    f: !Font,
    r: !Rend,
    s: &App_record,
    ox: PxSumNat,
    tab_idx: TabIx
): void = let
    val bw = nav_btn_w(s.hdr_h)
    val asz = nav_arrow_sz(s.hdr_h)
    val bx = nav_btn_x_back(ox)
    val fx = nav_btn_x_fwd(ox, s.hdr_h)
    val by = arith_add(s.tb_h, 3)
    val bh = arith_sub(s.hdr_h, 6)
    val can_b = tab_hist_can_back(s.tab_hists, tab_idx)
    val can_f = tab_hist_can_forward(s.tab_hists, tab_idx)
    val hb = in_rect(s.hoverx, s.hovery, bx, by, bw, bh)
    val hf = in_rect(s.hoverx, s.hovery, fx, by, bw, bh)
    val cb =
        if not(can_b) then
            col_line()
        else if hb then
            col_heading()
        else
            col_muted()
    val cf =
        if not(can_f) then
            col_line()
        else if hf then
            col_heading()
        else
            col_muted()
    val () =
        if can_b andalso hb then
            rend_rrect(r, bx, by, bw, bh, 5, col_surface())
        else
            ()
    val () =
        if can_f andalso hf then
            rend_rrect(r, fx, by, bw, bh, 5, col_surface())
        else
            ()
    val ax_off = px_half(arith_sub(bw, arith_add(arith_ndiv(asz, 2), 1)))
    val ay = arith_add(by, px_half(arith_sub(bh, asz)))
    val () = ui_draw_icon(f, r, UI_ICON_LEFT_ARROW, arith_add(bx, ax_off), ay, asz, cb)
in
    ui_draw_icon(f, r, UI_ICON_RIGHT_ARROW, arith_add(fx, ax_off), ay, asz, cf)
end

fun split_btn_w(hdr_h: ChromeHdrH): [w:int | 20 <= w; w <= PX_MAX + PX_MAX] int(w) =
    max(20, arith_sub(hdr_h, 6))

fun split_btn_x(
    ox: PxSumNat,
    pw: Px,
    hdr_h: ChromeHdrH
): [x:int | ~PX_SUM_MAX <= x; x <= PX_SUM_MAX + PX_SUM_MAX] int(x) =
    arith_sub(arith_add(ox, pw), arith_add(split_btn_w(hdr_h), 6))

fun draw_pane_split_button(r: !Rend, s: &App_record, ox: PxSumNat, pw: Px): void = let
    val bw = split_btn_w(s.hdr_h)
    val bx = split_btn_x(ox, pw, s.hdr_h)
    val by = arith_add(s.tb_h, 3)
    val hov = in_rect(s.hoverx, s.hovery, bx, by, bw, bw)
    val fg = if hov then col_heading() else col_muted()
    val () =
        if hov then
            rend_rrect(r, bx, by, bw, bw, 5, col_surface())
        else
            ()
    val ix = arith_add(bx, 5)
    val iy = arith_add(by, 5)
    val iw = max(6, arith_sub(bw, 10))
    val ih = max(6, arith_sub(bw, 10))
    val tr = col_clear()
    val () = rend_rrect_ex(r, ix, iy, iw, ih, 2, 2, 2, 2, tr, tr, 1, fg, 1)
in
    if is_off(s.split) then
        rend_rect(r, arith_add(ix, arith_ndiv(iw, 2)), arith_add(iy, 1), 1, arith_sub(ih, 2), fg)
    else
        rend_rect(
            r,
            arith_add(ix, 2),
            arith_add(iy, arith_ndiv(ih, 2)),
            max(1, arith_sub(iw, 4)),
            1,
            fg
        )
end

fun draw_crumb_rel(f: !Font, r: !Rend, s: &App_record, ox: PxSumNat, pw: Px, rel: !Buf): void = let
    val rlen = buf_len(rel)
    val hy = s.tb_h
    val doc_top = doc_top_y_of(s)
    val start0 = crumb_start_x(ox, s.hdr_h)
    val max_right = arith_sub(split_btn_x(ox, pw, s.hdr_h), 6)
    (* clamp: a header shorter than the font line starts the text at the header top *)
    val ty = arith_add(hy, arith_ndiv(max(0, arith_sub(s.hdr_h, font_line_h(f))), 2))
    val (pf_clip | outer) =
        rend_clip_push(r, start0, hy, max(1, arith_sub(max_right, start0)), s.hdr_h)
    val () =
        if rlen > 0 then let
            val lead = crumb_leading_offset(rel, rlen)
        in
            draw_crumb_segs_m(f, r, rel, lead, rlen, start0, ty, hy, doc_top, s.hoverx, s.hovery)
        end else
            ()
in
    rend_clip_pop(pf_clip | r, outer)
end

fun draw_pane_header_shown(
    f: !Font,
    r: !Rend,
    s: &App_record,
    ts: !Tabs,
    ox: PxSumNat,
    pw: Px,
    tab_idx: TabIx,
    is_active_pane: Toggle
): void = let
    val hy = s.tb_h
    val hdr_h = s.hdr_h
    val () = rend_rect(r, ox, hy, pw, hdr_h, col_bg())
    val () =
        if is_on(s.split) andalso is_on(is_active_pane) then
            rend_rect(r, ox, arith_add(hy, arith_sub(hdr_h, 2)), pw, 2, col_accent())
        else
            rend_rect(r, ox, arith_add(hy, arith_sub(hdr_h, 1)), pw, 1, col_line())
    val () = draw_pane_nav_buttons(f, r, s, ox, tab_idx)
    val () = draw_pane_split_button(r, s, ox, pw)
    var pbuf = buf_make(256)
    var rel = buf_make(256)
    val () = tabs_get_path(ts, tab_idx, pbuf)
    val () = pane_rel_path(s.vault, pbuf, rel)
    val () = draw_crumb_rel(f, r, s, ox, pw, rel)
    val () = buf_free(pbuf)
in
    buf_free(rel)
end

(* A narrow window has none: its bar names the note (narrow.hats). *)
fun draw_pane_header(
    f: !Font,
    r: !Rend,
    s: &App_record,
    ts: !Tabs,
    ox: PxSumNat,
    pw: Px,
    tab_idx: TabIx,
    is_active_pane: Toggle
): void =
    if is_on(s.narrow) then
        ()
    else
        draw_pane_header_shown(f, r, s, ts, ox, pw, tab_idx, is_active_pane)

(* The note title wraps like body text: rows break after a space; a word wider than the
   column breaks between code points. The title is drawn and measured at
   UI_DOC_TITLE_SCALE_NUM / UI_DOC_TITLE_SCALE_DEN of the document size by the same
   scaled text path, so a row that measured as fitting is drawn as measured. Byte
   positions are indexed: every scan step moves right and stays inside the title. *)
(* The rows of a title: each takes a byte of it, and an untitled note has one. *)
typedef TitleRows = [c:pos | c <= DOC_PX_ROWS] int(c)

(* Rows are 7/4 of the document line. *)
fun doc_title_row_h(doc_lh: PxNat): PxSumNat =
    quotient(arith_mul(doc_lh, UI_DOC_TITLE_SCALE_NUM), UI_DOC_TITLE_SCALE_DEN)

(* The height of the rows with the pads above and below them. *)
fun doc_title_extent(doc_lh: PxNat, rows: TitleRows): DocPx =
    docpx_rows(rows, doc_title_row_h(doc_lh))
        + llint_of_int(arith_add(UI_DOC_TITLE_TOP_PAD, UI_DOC_TITLE_BOTTOM_PAD))

fun doc_content_top_y{t:nat | t <= PX_SUM_MAX}(
    doc_top: int(t),
    doc_lh: PxNat,
    rows: TitleRows
): WindowH = docpx_height(llint_of_int(doc_top) + doc_title_extent(doc_lh, rows))

fun doc_title_fits{s,e:nat | s <= e}(
    f: !Font,
    r: !Rend,
    t: !Buf,
    st: int(s),
    en: int(e),
    max_w: PxNat,
    tmp: &Buf >> _
): bool = let
    val () = text_slice(t, st, en, tmp)
    val len = buf_len(tmp)
in
    font_width_scaled_buf(f, r, tmp, len, UI_DOC_TITLE_SCALE_NUM, UI_DOC_TITLE_SCALE_DEN) <= max_w
end

(* A code point starts at an ASCII byte or a lead byte (>= 0xC0), never at a UTF-8
   continuation byte (0x80..0xBF); past the end counts as a start. *)
fun doc_title_cp_start{p:int}(t: !Buf, p: int(p)): bool = let
    val b = buf_peek(t, p)
in
    b < 0x80 orelse b >= 0xC0
end

(* The last space p in (st, n), or n, before which [st, p) still fits; best when none does. *)
fun doc_title_word_end{s,p,n,b:nat | s <= p; p <= n; s <= b; b <= n; n <= SZ_MAX} .<n-p>. (
    f: !Font,
    r: !Rend,
    t: !Buf,
    st: int(s),
    p: int(p),
    n: int(n),
    max_w: PxNat,
    best: int(b),
    tmp: &Buf >> _
): [e:nat | s <= e; e <= n] int(e) =
    if p = n then (
        if doc_title_fits(f, r, t, st, n, max_w, tmp) then
            n
        else
            best
    ) else if p > st andalso buf_byte_is(t, p, CHAR_SPACE) then (
        if doc_title_fits(f, r, t, st, p, max_w, tmp) then
            doc_title_word_end(f, r, t, st, p + 1, n, max_w, p, tmp)
        else
            best
    ) else
        doc_title_word_end(f, r, t, st, p + 1, n, max_w, best, tmp)

(* The last code point boundary p in (st, n] before which [st, p) still fits; best when none does. *)
fun doc_title_cp_end{s,p,n,b:nat | s <= p; p <= n; s <= b; b <= n; n <= SZ_MAX} .<n-p>. (
    f: !Font,
    r: !Rend,
    t: !Buf,
    st: int(s),
    p: int(p),
    n: int(n),
    max_w: PxNat,
    best: int(b),
    tmp: &Buf >> _
): [e:nat | s <= e; e <= n] int(e) =
    if p = n then (
        if doc_title_fits(f, r, t, st, n, max_w, tmp) then
            n
        else
            best
    ) else if p > st andalso doc_title_cp_start(t, p) then (
        if doc_title_fits(f, r, t, st, p, max_w, tmp) then
            doc_title_cp_end(f, r, t, st, p + 1, n, max_w, p, tmp)
        else
            best
    ) else
        doc_title_cp_end(f, r, t, st, p + 1, n, max_w, best, tmp)

(* The first code point boundary at or after p: a row holds at least one code point. *)
fun doc_title_first_cp{p,n:nat | p <= n; n <= SZ_MAX} .<n-p>. (
    t: !Buf,
    p: int(p),
    n: int(n)
): [e:nat | p <= e; e <= n] int(e) =
    if p = n then
        n
    else if doc_title_cp_start(t, p) then
        p
    else
        doc_title_first_cp(t, p + 1, n)

(* End of the row starting at st: past st, so every row consumes title bytes. *)

fun doc_title_row_end{s,n:nat | s < n; n <= SZ_MAX}(
    f: !Font,
    r: !Rend,
    t: !Buf,
    st: int(s),
    n: int(n),
    max_w: PxNat,
    tmp: &Buf >> _
): [e:nat | s < e; e <= n] int(e) = let
    val word = doc_title_word_end(f, r, t, st, st, n, max_w, st, tmp)
in
    if word > st then
        word
    else let
        val cp = doc_title_cp_end(f, r, t, st, st, n, max_w, st, tmp)
    in
        if cp > st then
            cp
        else
            doc_title_first_cp(t, st + 1, n)
    end
end

(* The start of the next row: the spaces a break stands on are not drawn. *)
fun doc_title_skip_spaces{p,n:nat | p <= n; n <= SZ_MAX} .<n-p>. (
    t: !Buf,
    p: int(p),
    n: int(n)
): [q:nat | p <= q; q <= n] int(q) =
    if p >= n then
        p
    else if buf_byte_is(t, p, CHAR_SPACE) then
        doc_title_skip_spaces(t, p + 1, n)
    else
        p

(* Rows from st on, the row at st included: more than the rows counted before it. Every row
   takes at least one byte, so the rows counted before st are at most st. *)
fun doc_title_count{s,n,k:nat | s < n; k <= s; n <= SZ_MAX} .<n-s>. (
    f: !Font,
    r: !Rend,
    t: !Buf,
    st: int(s),
    n: int(n),
    max_w: PxNat,
    rows: int(k),
    tmp: &Buf >> _
): [c:nat | c > k; c <= k + n - s] int(c) = let
    val next = doc_title_skip_spaces(t, doc_title_row_end(f, r, t, st, n, max_w, tmp), n)
in
    if next < n then
        doc_title_count(f, r, t, next, n, max_w, rows + 1, tmp)
    else
        rows + 1
end

(* Rows the title takes in a column max_w wide; an untitled note keeps one empty row. *)
fun doc_title_rows(f: !Font, r: !Rend, t: !Buf, max_w: PxNat): TitleRows = let
    val n = buf_len(t)
in
    if n > 0 then let
        var tmp = buf_make(256)
        val rows = doc_title_count(f, r, t, 0, n, max_w, 0, tmp)
        val () = buf_free(tmp)
    in
        rows
    end else
        1
end

(* Paints the rows from st on, row after row from y; left is the number of rows still to paint. *)
fun doc_title_paint{k,s,n:nat | s <= n; n <= SZ_MAX} .<k>. (
    left: int(k),
    f: !Font,
    r: !Rend,
    t: !Buf,
    st: int(s),
    n: int(n),
    max_w: PxNat,
    x: TextX,
    y: PenPos,
    row_h: PxSumNat,
    tmp: &Buf >> _
): void =
    if left = 0 then
        ()
    else if st = n then
        ()
    else let
        val en = doc_title_row_end(f, r, t, st, n, max_w, tmp)
        val () = text_slice(t, st, en, tmp)
        val len = buf_len(tmp)
        (* why: font_draw_scaled_buf answers the drawn width; the row was measured to fit before it was drawn *)
        val () = seen_int(font_draw_scaled_buf(
            f,
            r,
            x,
            y,
            tmp,
            len,
            col_heading(),
            UI_DOC_TITLE_SCALE_NUM,
            UI_DOC_TITLE_SCALE_DEN
        ))
    in
        doc_title_paint(
            left - 1,
            f,
            r,
            t,
            doc_title_skip_spaces(t, en, n),
            n,
            max_w,
            x,
            pen_of(y + row_h),
            row_h,
            tmp
        )
    end

fun resolve_doc_name_step(ts: !Tabs, tab_idx: TabIx, pbuf: !Buf, tbuf: &Buf >> Buf): void = let
    val plen = buf_len(pbuf)
in
    if plen > 0 then
        base_name_no_md(pbuf, tbuf)
    else (
        tabs_get_title(ts, tab_idx, tbuf);
        strip_md_ext(tbuf)
    )
end

fun resolve_doc_header_name(ts: !Tabs, tab_idx: TabIx, tbuf: &Buf >> Buf): void = let
    var pbuf = buf_make(256)
    val () = tabs_get_path(ts, tab_idx, pbuf)
    val () = resolve_doc_name_step(ts, tab_idx, pbuf, tbuf)
in
    buf_free(pbuf)
end

(* How the pages are shown now. *)
fun page_look_of(s: &App_record): PageLook = @{view = s.viewmode, columns = s.run.wrap_columns}

(* Whether the bar of a narrow window is the only place that names the note: on a phone the title would take a part of the
   page that does not scroll away. *)
#if defined(ANTHRACITE_ANDROID)
#then
macdef BAR_NAMES_ALONE = true
#else
macdef BAR_NAMES_ALONE = false

#endif

(* What is above the text of a page. *)
datatype PageHead =
    | HeadTitle
    | HeadPad

fun page_head_of(s: &App_record): PageHead =
    if BAR_NAMES_ALONE andalso is_on(s.narrow) then
        HeadPad()
    else
        HeadTitle()

(* The room above the text of a page without a title. *)
#define UNTITLED_PAGE_PAD 8

(* Title rows of the tab shown in the pane at ox, pw wide; the font is at the document size. *)
fun pane_title_rows(
    f: !Font,
    r: !Rend,
    ts: !Tabs,
    tab_idx: TabIx,
    ox: PxSumNat,
    pw: Px,
    look: PageLook
): TitleRows = let
    var tbuf = buf_make(128)
    val () = resolve_doc_header_name(ts, tab_idx, tbuf)
    val column = tab_text_column(f, r, ts, tab_idx, ox, pw, look)
    val rows = doc_title_rows(f, r, tbuf, column.w)
    val () = buf_free(tbuf)
in
    rows
end

(* The top of the document body in the pane at ox, pw wide: below its wrapped title when it has one. *)
fun pane_content_top_y{t:nat | t <= PX_SUM_MAX}(
    f: !Font,
    r: !Rend,
    ts: !Tabs,
    tab_idx: TabIx,
    ox: PxSumNat,
    pw: Px,
    doc_top: int(t),
    doc_lh: PxNat,
    look: PageLook,
    head: PageHead
): WindowH =
    case+ head of
    | HeadTitle() =>
        doc_content_top_y(doc_top, doc_lh, pane_title_rows(f, r, ts, tab_idx, ox, pw, look))
    | HeadPad() => docpx_height(llint_of_int(doc_top) + llint_of_int(UNTITLED_PAGE_PAD))

fun draw_pane_title_rows(
    f: !Font,
    r: !Rend,
    s: &App_record,
    ts: !Tabs,
    ox: PxSumNat,
    pw: Px,
    tab_idx: TabIx,
    doc_lh: PxNat
): void = let
    val doc_top = page_top_y_of(s)
    var tbuf = buf_make(128)
    val () = resolve_doc_header_name(ts, tab_idx, tbuf)
    val column = tab_text_column(f, r, ts, tab_idx, ox, pw, page_look_of(s))
    val colx = column.x
    val colw = column.w
    val rows = doc_title_rows(f, r, tbuf, colw)
    val th = docpx_height(doc_title_extent(doc_lh, rows))
    val () = rend_rect(r, ox, doc_top, pw, th, col_bg())
    val (pf_clip | outer) = rend_clip_push(r, ox, doc_top, pw, th)
    var tmp = buf_make(256)
    val tlen = buf_len(tbuf)
    val () = doc_title_paint(
        rows,
        f,
        r,
        tbuf,
        0,
        tlen,
        colw,
        colx,
        pen_of(doc_top + UI_DOC_TITLE_TOP_PAD),
        doc_title_row_h(doc_lh),
        tmp
    )
    val () = buf_free(tmp)
    val () = rend_rect(r, colx, doc_top + th - 8, colw, 1, col_line())
    val () = rend_clip_pop(pf_clip | r, outer)
in
    buf_free(tbuf)
end

(* What is above the text of a page: its title, or the room without one. *)
fun draw_pane_doc_title(
    f: !Font,
    r: !Rend,
    s: &App_record,
    ts: !Tabs,
    ox: PxSumNat,
    pw: Px,
    tab_idx: TabIx,
    doc_lh: PxNat
): void =
    case+ page_head_of(s) of
    | HeadTitle() => draw_pane_title_rows(f, r, s, ts, ox, pw, tab_idx, doc_lh)
    | HeadPad() => rend_rect(r, ox, page_top_y_of(s), pw, UNTITLED_PAGE_PAD, col_bg())

fun open_dirs_add_line(open_dirs: &Buf >> _, dir: !Buf): void =
    if buf_len(dir) > 0 andalso not(is_in_lines(open_dirs, dir)) then (
        buffer_append_all(open_dirs, dir);
        buf_push(open_dirs, CHAR_LF)
    ) else
        ()

fun push_slash_if_needed(dst: &Buf >> _, src: !Buf): void = let
    val n = buf_len(src)
in
    if n > 0 andalso not(buf_byte_is(src, arith_sub(n, 1), CHAR_SLASH)) then
        buf_push(dst, CHAR_SLASH)
    else
        ()
end

(* Every directory of the chain rel[0, e) for each segment end e (the segment walk above). *)
fun open_dirs_add_chain_m{i,n:nat | i <= n; n <= SZ_MAX} .<n-i>. (
    open_dirs: &Buf >> _,
    vault: !Buf,
    rel: !Buf,
    i: int(i),
    n: int(n)
): void =
    if i >= n then
        ()
    else let
        val sl = next_slash(rel, i, n)
        var full = buf_make(256)
        val () = buffer_append_all(full, vault)
        val () = push_slash_if_needed(full, vault)
        val () = append_stored(full, rel, 0, sl, "open_dir")
        val () = open_dirs_add_line(open_dirs, full)
        val () = buf_free(full)
    in
        if sl < n then
            open_dirs_add_chain_m(open_dirs, vault, rel, arith_add(sl, 1), n)
        else
            ()
    end

(* The visible row vi = k - left of the k visible rows; left counts the rows still to test. *)
fun tree_view_index_of_source_m{k,left:nat | left <= k} .<left>. (
    left: int(left),
    k: int(k),
    s: &App_record,
    wanted_src: MetaRow
): [r:int | ~1 <= r; r < k] int(r) =
    if left = 0 then
        ~1
    else let
        val vi = arith_sub(k, left)
        val src = tree_source_for_view(s, vi)
    in
        if src < 0 then
            ~1
        else if src = wanted_src then
            vi
        else
            tree_view_index_of_source_m(left - 1, k, s, wanted_src)
    end

fun tree_view_index_of_source(
    s: &App_record,
    wanted_src: MetaRow
): [r:int | ~1 <= r; r <= TREE_ROWS_MAX] int(r) = let
    val k = tree_visible_count(s)
in
    tree_view_index_of_source_m(k, k, s, wanted_src)
end

fun tree_reveal_focus_row(s: &App_record >> _, src_row: TreeSource): void =
    if src_row < 0 then
        ()
    else let
        val () = tree_select(s, src_row)
        val () = s.tree_flash_row := src_row
        val () = s.tree_flash_until_ns := s.now + 1000000000LL
        val vi = tree_view_index_of_source(s, src_row)
    in
        if vi >= 0 then
            tree_scroll_to_show(s, vi, s.last_h)
        else
            ()
    end

(* Open every directory of dirs (a vault-relative directory path, possibly
   empty), then select and flash the tree row of the vault-relative path rel. *)
fun app_reveal_in_tree(pf: !Ingress | s: &App_record >> _, dirs: !Buf, rel_prefix: !Buf): void = let
    val () =
        if s.tn > 0 then
            sync_open_dirs_from_tree(s)
        else
            ()
    val () = s.side := SideFiles
    val () = s.qfocus := Off
    val () = open_dirs_add_chain_m(s.open_dirs, s.vault, dirs, 0, buf_len(dirs))
    val () = tree_select(s, ~1)
    val () = s.tn := 0
    val () = s.tree_seen_n := ~1
    val () = s.treedirty := On
    val () = ensure_tree_fresh(pf | s)
    var target = buf_make(256)
    val () = buffer_append_all(target, s.vault)
    val () = push_slash_if_needed(target, s.vault)
    val () = buffer_append_all(target, rel_prefix)
    val src_row = find_tree_row_by_path(s.tree, s.tmeta, s.tn, target)
    val () = buf_free(target)
    val () = tree_reveal_focus_row(s, src_row)
in
    save_app_session(pf | s)
end

fun app_reveal_rel_in_tree(pf: !Ingress | s: &App_record >> _, rel_prefix: !Buf): void = let
    val dirs = buffer_clone(rel_prefix)
    val () = app_reveal_in_tree(pf | s, dirs, rel_prefix)
in
    buf_free(dirs)
end

(* The open page: its parent directories are opened and its own row flashes. *)
fun app_reveal_file_in_tree(pf: !Ingress | s: &App_record >> _, rel_file: !Buf): void = let
    var dirs: Buf = buf_make(256)
    (* a file in the vault root has no slash and so no parent directories: dirs stays empty *)
    val () = dirname_of(rel_file, dirs)
    val () = app_reveal_in_tree(pf | s, dirs, rel_file)
in
    buf_free(dirs)
end

(* The end of the segment under click_x (the segment walk of draw_crumb_segs_m), ~1 when none. *)
fun crumb_hit_end_m{i,n:nat | i <= n; n <= SZ_MAX} .<n-i>. (
    f: !Font,
    r: !Rend,
    rel: !Buf,
    i: int(i),
    n: int(n),
    cur_x: PenPos,
    click_x: Px
): [e:int | ~1 <= e; e <= n] int(e) =
    if i >= n then
        ~1
    else let
        val sl = next_slash(rel, i, n)
        val sw = crumb_seg_width(f, r, rel, i, sl)
    in
        if click_x >= cur_x andalso click_x < cur_x + sw then
            sl
        else if sl < n then let
            val sep_w = font_width(f, r, c_str_ptr(" / "), 3)
        in
            crumb_hit_end_m(f, r, rel, arith_add(sl, 1), n, pen_of(cur_x + (sw + sep_w)), click_x)
        end else
            ~1
    end

(* A step in a tab's history: to the note before, or to the one after. *)
datatype NavWay =
    | NavBack
    | NavForward

fun nav_way_back(way: NavWay): NavWay =
    case+ way of
    | NavBack() => NavForward
    | NavForward() => NavBack

fun nav_leads(s: &App_record >> _, idx: TabIx, way: NavWay): bool =
    case+ way of
    | NavBack() => tab_hist_can_back(s.tab_hists, idx)
    | NavForward() => tab_hist_can_forward(s.tab_hists, idx)

fun run_nav_step(
    s: &App_record >> _,
    idx: TabIx,
    way: NavWay,
    cp: !Buf,
    csc: DocY,
    cc: Nat,
    np: &Buf >> Buf,
    nsc: &DocY >> _,
    nc: &Nat >> _
): bool = let
    val hl = app_take_tab_hists(s)
    val @(hl2, ok) = (
        case+ way of
        | NavBack() => tab_hist_back(hl, idx, cp, csc, cc, np, nsc, nc)
        | NavForward() => tab_hist_forward(hl, idx, cp, csc, cc, np, nsc, nc)
    ): @(TabHistList, bool)
    val () = app_put_tab_hists(s, hl2)
in
    ok
end

(* The step way of tab idx's history taken back: from the place it led to (np, its scroll and
   caret) to the one before. *)
fun nav_undo(s: &App_record >> _, idx: TabIx, way: NavWay, np: !Buf, nsc: DocY, nc: Nat): void = let
    var back_p: Buf = buf_make(256)
    var back_sc: DocY = 0LL
    var back_c: Nat = 0
    (* why: the step just taken can be taken back *)
    val _ = run_nav_step(s, idx, nav_way_back(way), np, nsc, nc, back_p, back_sc, back_c)
in
    buf_free(back_p)
end

(* The history step's note np opened in tab idx at its scroll and caret (nothing for an
   empty path). *)
fun nav_open(
    pf: !Ingress | s: &App_record >> _,
    ts: Tabs,
    idx: TabIx,
    np: !Buf,
    nsc: DocY,
    nc: Nat
): TabPlaced =
    if buf_len(np) > 0 then (
        case+ app_open_over(pf | s, ts, idx, buffer_clone(np)) of
        | ~TabShown(ts2) => let
                val ts3 = tabs_set_scroll(ts2, idx, nsc)
            in
                TabShown(tabs_set_caret(ts3, idx, nc))
            end
        | ~TabKept(ts2) => TabKept(ts2)
    ) else
        TabKept(ts)

(* The tab a pane shows; without a split the left one's stands for both. *)
fun pane_tab_ix(s: &App_record, pane: PaneIx): TabIx =
    if pane = 1 andalso is_on(s.split) then
        s.righti
    else
        s.active

(* The history of tab idx one step on and the note there opened; when it was not opened the history
   steps back to where it was. *)
fun nav_go(pf: !Ingress | s: &App_record >> _, ts: Tabs, idx: TabIx, way: NavWay): Tabs = let
    var cp = buf_make(256)
    var np: Buf = buf_make(256)
    val () = tabs_get_path(ts, idx, cp)
    val csc = tabs_get_scroll(ts, idx)
    val cc = tabs_caret(ts, idx)
    var nsc: DocY = 0LL
    var nc: Nat = 0
    val ok = run_nav_step(s, idx, way, cp, csc, cc, np, nsc, nc)
    val placed = (
        if ok then
            nav_open(pf | s, ts, idx, np, nsc, nc)
        else
            TabKept(ts)
    ): TabPlaced
    val ts2 = (
        case+ placed of
        | ~TabShown(ts2) => ts2
        | ~TabKept(ts2) => let
                val () =
                    if ok then
                        nav_undo(s, idx, way, np, nsc, nc)
                    else
                        ()
            in
                ts2
            end
    ): Tabs
    val () = buf_free(cp)
    val () = buf_free(np)
in
    ts2
end

(* A step in the history of the tab a pane shows. The tab's own note is saved first; one that could
   not be saved keeps its tab. *)
fun tabs_nav_step(
    pf: !Ingress | s: &App_record >> _,
    ts: Tabs,
    pane: PaneIx,
    way: NavWay
): Tabs = let
    val idx = pane_tab_ix(s, pane)
in
    if not(nav_leads(s, idx, way)) then
        ts
    else if app_tab_leave(pf | s.notice, ts, idx, s.vault) then
        nav_go(pf | s, ts, idx, way)
    else
        ts
end

fun reveal_seg_if{e:nat}(pf: !Ingress | s: &App_record >> _, rel: !Buf, hit_end: int(e)): void = let
    val lead = crumb_leading_offset(rel, hit_end)
in
    if hit_end > lead then let
        var seg = buf_make(256)
        val () = text_slice(rel, lead, hit_end, seg)
        val () = app_reveal_rel_in_tree(pf | s, seg)
    in
        buf_free(seg)
    end else
        ()
end

fun click_crumb_rel(
    pf: !Ingress | f: !Font,
    r: !Rend,
    s: &App_record >> _,
    pane_ox: PxSumNat,
    pw: Px,
    click_x: Px,
    rel: !Buf,
    rel_file: !Buf
): void = let
    val rlen = buf_len(rel)
    val start0 = crumb_start_x(pane_ox, s.hdr_h)
    val max_right = arith_sub(split_btn_x(pane_ox, pw, s.hdr_h), 6)
in
    if rlen > 0 andalso click_x >= start0 andalso click_x < max_right then let
        val lead = crumb_leading_offset(rel, rlen)
        val hit_end = crumb_hit_end_m(f, r, rel, lead, rlen, start0, click_x)
    in
        (* hit_end is ~1 (no segment) or a segment end, at most rlen (the last one) *)
        if hit_end < 0 then
            ()
        else if hit_end < rlen then
            reveal_seg_if(pf | s, rel, hit_end)
        else if buf_len(rel_file) > 0 then
            app_reveal_file_in_tree(pf | s, rel_file)
        else
            ()
    end else
        ()
end

fun handle_crumb_click(
    pf: !Ingress | f: !Font,
    r: !Rend,
    s: &App_record >> _,
    ts: !Tabs,
    pane_ox: PxSumNat,
    pw: Px,
    tab_idx: TabIx,
    click_x: Px
): void = let
    var pbuf = buf_make(256)
    var rel = buf_make(256)
    val () = tabs_get_path(ts, tab_idx, pbuf)
    var rel_file = buf_make(256)
    val () = pane_rel_path(s.vault, pbuf, rel)
    val () = pane_rel_file(s.vault, pbuf, rel_file)
    val () = click_crumb_rel(pf | f, r, s, pane_ox, pw, click_x, rel, rel_file)
    val () = buf_free(pbuf)
    val () = buf_free(rel_file)
in
    buf_free(rel)
end

fun handle_pane_header_click(
    pf: !Ingress | f: !Font,
    r: !Rend,
    s: &App_record >> _,
    ts: Tabs,
    pane: PaneIx,
    x: Px,
    pane_ox: PxSumNat,
    pw: Px
): Tabs = let
    val () = s.focus := toggle_of(pane = 1)
    val () = s.editor_focused := Off
    val bw = nav_btn_w(s.hdr_h)
    val bx = nav_btn_x_back(pane_ox)
    val fx = nav_btn_x_fwd(pane_ox, s.hdr_h)
    val sbx = split_btn_x(pane_ox, pw, s.hdr_h)
    val sbw = split_btn_w(s.hdr_h)
    val tab_idx = pane_tab_ix(s, pane)
in
    if x >= bx andalso x < arith_add(bx, bw) then
        tabs_nav_step(pf | s, ts, pane, NavBack)
    else if x >= fx andalso x < arith_add(fx, bw) then
        tabs_nav_step(pf | s, ts, pane, NavForward)
    else if x >= sbx andalso x < arith_add(sbx, sbw) then
        (toggle_split_pane(pf | s); ts)
    else (
        handle_crumb_click(pf | f, r, s, ts, pane_ox, pw, tab_idx, x);
        ts
    )
end
