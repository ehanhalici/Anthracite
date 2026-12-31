staload "data_font/text/font_text_draw.sats"

fun prefs_fields_ok(s: !Session): bool =
    case+ s of
    | SessionOf(px, dpx, vm, sp, so, sw, act, ri, ts, od) =>
        px = 21 andalso dpx = 44 andalso sw = 310

(* Every choice, each away from its default: the top of its range, or the bottom when the
   default is the top. *)
fun test_choice(o: Opt): OptValue =
    if opt_default(o) = opt_max(o) then
        opt_min(o)
    else
        opt_max(o)

fun choices_set{k:nat | k <= OPT_COUNT} .<OPT_COUNT-k>. (i: int(k), run: RunPrefs): RunPrefs =
    if i >= OPT_COUNT then
        run
    else let
        val o = opt_at(i)
    in
        choices_set(i + 1, opt_set(run, o, test_choice(o)))
    end

fun choices_kept{k:nat | k <= OPT_COUNT} .<OPT_COUNT-k>. (i: int(k), run: RunPrefs): bool =
    if i >= OPT_COUNT then
        true
    else let
        val o = opt_at(i)
    in
        if opt_get(run, o) = test_choice(o) then
            choices_kept(i + 1, run)
        else
            false
    end

fun selftest_prefs_roundtrip(pf: !Ingress | ): natLte(1) = let
    val chosen = choices_set(0, run_prefs_default())
    val () = config_save_prefs(pf | 21, 44, 310, SortModifiedNew, chosen)
    var s = session_missing()
    val loaded = config_load_prefs(pf | s)
    val sort = config_load_tree_sort(pf | )
    val @(_, run) = config_load_choices(pf | )
    val ok =
        prefs_fields_ok(s)
            andalso tree_sort_code(sort) = tree_sort_code(SortModifiedNew)
            andalso choices_kept(0, run)
    val () = session_free(s)
in
    case+ loaded of
    | ~PrefsLoaded() => if ok then 1 else 0
    | ~PrefsLacking(_) => 0
end

(* The checks of selftest_live_preview_heading, on a Font with the default face; frees it. *)
fun selftest_live_preview_heading_on(f: Font, r: !Rend, native: bool): natLte(1) = let
    val () = font_set_px(f, 20)
    val lh = font_line_h(f)
    var d: Doc = doc_open()
    val txt = "# Big Heading\nnormal **bold** text\n"
    val () = (
        case+ strlen_of(txt) of
        | ~StrlenFits(n) => doc_insert(d, c_str_ptr(txt), n)
        | ~StrlenTooLong() => ()
    )
    val () = doc_set_cursor_active(d, On)
    val () = doc_set_caret_move(d, 15)
    var cache: Cache = cache_empty();
    var vault = buf_make(8);
    var scratch = buf_make(256)
    val h = prepare_document_layout(f, d, cache, r, vault, lh, 720, ViewEdit)
    val h_step = doc_line_extent(d, 0)
    val b_step = doc_line_extent(d, 1)
    val l0_prev = doc_line_is_preview(d, Off, 0)
    val l1_raw = not(doc_line_is_preview(d, Off, 1))
    val () = doc_set_cursor_active(d, Off)
    val blurred_all_prev = doc_line_is_preview(d, Off, 0) andalso doc_line_is_preview(d, Off, 1)
    val () = pending_work_publish(cache_free(cache));
    val () = buf_free(vault);
    val () = buf_free(scratch)
    val () = pending_work_publish(doc_free(d));
    val () = font_close(f, r)
in
    if native
        andalso h > 0LL
        andalso h_step > b_step
        andalso l0_prev
        andalso l1_raw
        andalso blurred_all_prev
    then
        1
    else
        0
end

fun selftest_live_preview_heading(pf: !Ingress | r: !Rend): natLte(1) = let
    val f = font_open()
    val native = engine_ready(workspace_font_start(pf | f))
in
    case+ font_load_default(pf | f) of
    | ~FaceLoaded() => selftest_live_preview_heading_on(f, r, native)
    | ~FaceLoadFailed(_) => let
            val () = font_close(f, r)
        in
            0
        end
end

fun selftest_tab_of(name: string, rest: Tabs): Tabs = let
    var path = buf_make(16)
    val () = buffer_append_string(path, name)
in
    app_tabs_put(tabs_append(rest, doc_open(), path, buf_make(0), 0LL))
end

fun second_pane_right{n:nat}(ts: !SessionTabs(n)): bool =
    case+ ts of
    | STabsNil() => false
    | STabsCons(p, _, sc, pn, rest) =>
        case+ rest of
        | STabsNil() => false
        | STabsCons(p2, _, sc2, pn2, rest2) => tab_pane_code(pn) = 0 andalso tab_pane_code(pn2) = 1

fun session_fields_ok(s: !Session): bool =
    case+ s of
    | SessionOf(px, dpx, vm, sp, so, sw, act, ri, ts, od) => let
            val act_ok = (
                case+ act of
                  Some_vt(i) => (i = 0)
                | None_vt() => false
            ): bool
            val ri_ok = (
                case+ ri of
                  Some_vt(i) => (i = 1)
                | None_vt() => false
            ): bool
            val panes_ok = second_pane_right(ts)
        in
            px = 22
                andalso dpx = 64
                andalso sp
                andalso so
                andalso sw = 260
                andalso buf_len(od) > 0
                andalso act_ok
                andalso ri_ok
                andalso panes_ok
        end

fun selftest_session_roundtrip(pf: !Ingress | root: string): natLte(1) = let
    var tp = buf_make(8);
    val () = buf_push(tp, 0);
    val () = buf_push(tp, 1)
    var od = buf_make(16);
    val () = buffer_append_string(od, "folder\n")
    val two = selftest_tab_of("b.md", selftest_tab_of("a.md", TNil()))
    val () = config_save_session(
        pf | root,
        @{
            font_px = 22,
            doc_font_px = 64,
            viewmode = ViewEdit(),
            split = On(),
            active = 0,
            righti = 1,
            side_open = On(),
            sidew = 260
        },
        tp,
        od,
        two
    )
    val () = pending_work_publish(tabs_free(two))
    val s = config_load_session(pf | root)
    val ok = (if session_fields_ok(s) then 1 else 0): natLte(1)
    val () = session_free(s)
    val () = buf_free(tp);
    val () = buf_free(od)
in
    ok
end

fun selftest_files(pf: !Ingress | root: string): natLte(1) = let
    val sub = need_path_in(root, "sub")
    val made = ingress_told("selftest", ingress_mkdir(pf | buffer_c_string(sub)))
    val () =
        if made then
            ()
        else
            println!("event=selftest_fixture status=failed reason=mkdir_failed")
    val src = need_path_in(root, "move.md")
    var one = buf_make(4)
    val () = buffer_append_string(one, "x\n")
    val wrote = app_write_text(pf | src, one)
    val dstp = need_path_in(root, "sub/move.md")
    val move_ok = selftest_move_ops(pf | sub, src, dstp)
    val tree_ok = selftest_session_check_tree()
    val sess_ok = selftest_session_roundtrip(pf | root)
    val prefs_ok = selftest_prefs_roundtrip(pf | )
    val () = buf_free(sub);
    val () = buf_free(src)
    val () = buf_free(one);
    val () = buf_free(dstp)
in
    (
        if wrote = 1
            andalso move_ok = 1
            andalso tree_ok = 1
            andalso sess_ok = 1
            andalso prefs_ok = 1
        then
            1
        else
            0
    )
end

fun selftest_draw_doc{nD1,tD1:nat}(
    fnt: !Font,
    r: !Rend,
    doc: !DocOf(nD1, tD1),
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
): void = let
    val () = draw_nodes(
        fnt,
        r,
        doc,
        0,
        0,
        800,
        600,
        0LL,
        18,
        vault,
        cache,
        scratch,
        0,
        ViewEdit,
        TEXT_COLUMNS_DEFAULT
    )
    val () = draw_nodes(
        fnt,
        r,
        doc,
        0,
        0,
        800,
        600,
        0LL,
        18,
        vault,
        cache,
        scratch,
        0,
        ViewRead,
        TEXT_COLUMNS_DEFAULT
    )
    val () = draw_doc(fnt, r, doc, 0, 0, 800, 600, 0LL, 18, vault, cache, scratch, ViewRead)
    val () = font_set_px(fnt, 80)
    var t = buf_make(16);
    val () = buffer_append_string(t, "Baslik")
    val tlen = buf_len(t)
    (* why: the drawn width is not needed after painting *)
    val () = seen_int(font_draw_scaled_buf(fnt, r, 20, 20, t, tlen, col_heading(), 7, 4))
    val () = buf_free(t)
    val () = font_set_px(fnt, 16)
in
end

fun selftest_nav_and_scroll(pf: !Ingress | fnt: !Font, r: !Rend): natLte(1) = let
    val track = @{top = UI_DOC_TOP_Y, track_h = 500, total = 2000LL, vis = 500}: ListTrack
    val thumb = scrollbar_thumb(track, 750LL)
    val sc = scrollbar_drag(track, selftest_px(arith_add(UI_DOC_TOP_Y, thumb.off), 0), 0)
    var p = buf_make(64);
    val () = buffer_append_string(p, "/sub/very_long_note_name_for_truncation.md")
    val dummy = app_tabs_open(pf | TNil(), p)
    var tp = buf_make(4);
    val () = buf_push(tp, 0)
    var ti: TabIx = 0;
    var bx: int = 0;
    var ov: bool = false
    (* one tab at x 80 in a strip one full tab wide *)
    val st = @{x = 80, avail = UI_TAB_FIXED_WIDTH, count = 1}: TabStrip
    val run = tab_strip_run(st, tab_scroll_none())
    val () = tab_hover_run(fnt, r, dummy, run, 120, 0, tp, ti, bx, ov)
    (* the pointer at x 0 is left of the strip: no tab is hovered *)
    val d2 = draw_tabrow_run(fnt, r, dummy, run, 0, 0, tp, 0, 0)
    val () = ui_scroll_bar(
        r,
        780,
        UI_DOC_TOP_Y,
        UI_SCROLLBAR_IDLE_WIDTH,
        400,
        Vertical,
        2000LL,
        400,
        sc,
        On,
        Off
    )
    val cw_wide = editor_colw(fnt, r, 0, 1400, @{view = ViewEdit(), columns = TEXT_COLUMNS_DEFAULT})
    val cw_narrow =
        editor_colw(fnt, r, 0, 400, @{view = ViewEdit(), columns = TEXT_COLUMNS_DEFAULT})
    (* the column follows the chosen width: fewer characters, a narrower column *)
    val cw_least =
        editor_colw(fnt, r, 0, 1400, @{view = ViewEdit(), columns = TEXT_COLUMNS_MIN_VALUE})
    val cw_most =
        editor_colw(fnt, r, 0, 4000, @{view = ViewEdit(), columns = TEXT_COLUMNS_MAX_VALUE})
    val col_ok =
        cw_wide > 300
            andalso cw_wide <= 1200
            andalso cw_narrow < cw_wide
            andalso cw_narrow > 200
            andalso cw_least < cw_wide
            andalso cw_most > cw_wide
    val ok =
        if bx > 0 andalso thumb.len > 0 andalso UI_TAB_FIXED_WIDTH > 0 andalso col_ok then
            1
        else
            0
    val () = pending_work_publish(tabs_free(d2))
    val () = buf_free(tp)
in
    ok
end

fun selftest_widgets_a(fnt: !Font, r: !Rend, scratch: !Buf): void = let
    val () = ui_draw_border(r, 10, 10, 100, 50, 1, col_line())
    val () = ui_draw_shadow(r, 10, 10, 100, 50, 4)
    val () = ui_draw_icon(fnt, r, UI_ICON_FOLDER, 12, 12, 12, col_accent())
    val () = ui_divider(r, 0, 0, 100, Horizontal)
    val () = ui_badge(fnt, r, 20, 50, "badge", col_bar(), col_accent())
    val () = ui_button(fnt, r, 20, 70, 80, 24, "button", Off, Off)
    val () = ui_hover_label(fnt, r, 20, 100, 80, 20, "hover", Off)
    val () = ui_expander(fnt, r, 20, 125, On, Off)
    val () = ui_scroll_bar(r, 20, 210, 8, 100, Vertical, 500LL, 100, 50LL, Off, Off)
    val () = ui_line_edit_draw(fnt, r, 20, 320, 120, 24, scratch, 0, 0, On, "test")
in
end

fun selftest_widgets_b(fnt: !Font, r: !Rend): void = let
    val () = ui_pane_begin(r, 150, 10, 200, 150, col_bg())
    val () = ui_pane_draw_header(fnt, r, 150, 10, 200, "Pane Header", On)
    val () = ui_menu_bar_button(fnt, r, 150, 200, 60, 24, "Menu", On, Off)
    val () = ui_icon_button(fnt, r, UI_ICON_SETTINGS, "Options", 150, 230, 80, 24, Off, Off)
    val () = ui_cell(fnt, r, 150, 260, 160, 20, 0, On, On, UI_ICON_FOLDER, "Doc", "5 kb", On, Off)
    val () = ui_loading_overlay(fnt, r, 800, 600, 50, "Loading", "Please wait...")
    val () = ui_error_label(fnt, r, 150, 315, "Error")
    val () = ui_help_label(fnt, r, 150, 335, "Help")
in
end

fun selftest_draw(
    pf: !Ingress | r: !Rend,
    doc: Doc,
    cache0: Cache,
    vault: Buf,
    scratch0: Buf
): natLte(1) = let
    val fnt = font_open()
    val native = engine_ready(workspace_font_start(pf | fnt))
    val () = rend_begin(r, 800, 600)
    var cache: Cache = cache0
    var scratch = scratch0
    val () = selftest_draw_doc(fnt, r, doc, vault, cache, scratch)
    val () = selftest_widgets_a(fnt, r, scratch)
    val () = selftest_widgets_b(fnt, r)
    val nav_ok = selftest_nav_and_scroll(pf | fnt, r)
    val () = font_close(fnt, r)
    val () = pending_work_publish(doc_free(doc))
    val () = pending_work_publish(cache_free(cache))
    val () = buf_free(vault)
    val () = buf_free(scratch)
in
    if native then nav_ok else 0
end

fun selftest_report(
    search_ok: Toggle,
    flow_ok: Toggle,
    ih: WindowH,
    chrome_ok: Toggle,
    files_ok: Toggle
): [r:nat | r <= 1] int(r) = let
    val () = print("ui search=")
    val () = print_int(toggle_int(search_ok))
    val () = print(" flow=")
    val () = print_int(toggle_int(flow_ok))
    val () = print(" h=")
    val () = print_int(ih)
    val () = print(" chrome=")
    val () = print_int(toggle_int(chrome_ok))
    val () = print(" files=")
    val () = print_int(toggle_int(files_ok))
    val () = print_newline()
in
    (
        if is_on(search_ok) andalso is_on(flow_ok) andalso is_on(chrome_ok) andalso is_on(files_ok)
        then
            1
        else
            0
    )
end

fun chk_var_rows_m{n,m,j:nat | m + j == n; n <= MENU_ROWS_MAX} .<m>. (
    rem: int(m),
    fnt: !Font,
    r: !Rend,
    mv: MenuVariantOf(n),
    mw: PxSumNat,
    i: int(j)
): bool =
    if rem = 0 then
        true
    else let
        val lbl = menu_var_label(mv, i)
        val tw = label_px(fnt, r, lbl)
        val has_sub = not(is_sub_none(menu_var_submenu(mv, i)))
        val pr = (
            if has_sub then
                UI_MENU_SUB_PAD_R
            else
                UI_MENU_PAD_R
        ): PxNat
        val fits = arith_add(UI_MENU_PAD_L, arith_add(tw, pr)) <= mw
        val ry = arith_add(40, menu_var_row_y(mv, i, RowsForMouse))
        val mid_y = arith_add(ry, arith_ndiv(UI_MENU_ITEM_HEIGHT, 2))
        val hit_ok = menu_hit_root(mv, 40, 40, mw, 50, mid_y, RowsForMouse) = i
    in
        if fits andalso hit_ok then
            chk_var_rows_m(rem - 1, fnt, r, mv, mw, i + 1)
        else
            false
    end

fun chk_var_one(fnt: !Font, r: !Rend, mv: MenuVariant): bool = let
    val mw = menu_var_measure_width(fnt, r, mv)
    val n = menu_var_count(mv)
in
    chk_var_rows_m(n, fnt, r, mv, mw, 0)
end

fun chk_sub_rows_m{n,m,j:nat | m + j == n; n <= MENU_ROWS_MAX} .<m>. (
    rem: int(m),
    fnt: !Font,
    r: !Rend,
    sub: SubmenuOf(n),
    sw: PxSumNat,
    i: int(j)
): bool =
    if rem = 0 then
        true
    else let
        val lbl = menu_sub_label(sub, i)
        val tw = label_px(fnt, r, lbl)
        val fits = arith_add(UI_MENU_PAD_L, arith_add(tw, UI_MENU_PAD_R)) <= sw
        val ry = arith_add(100, menu_sub_row_y(sub, i, RowsForMouse))
        val mid_y = arith_add(ry, arith_ndiv(UI_MENU_ITEM_HEIGHT, 2))
        val hit_ok = menu_hit_sub(sub, 100, 100, sw, 110, mid_y, RowsForMouse) = i
    in
        if fits andalso hit_ok then
            chk_sub_rows_m(rem - 1, fnt, r, sub, sw, i + 1)
        else
            false
    end

fun chk_sub_vp_one(
    fnt: !Font,
    r: !Rend,
    sub: SubmenuL1,
    mx: Px,
    my: PxSum,
    w: PxPos,
    h: PxSumPos
): bool = let
    val mw = menu_var_measure_width(fnt, r, MenuVarEditText)
    val sw_meas = menu_sub_measure_width(fnt, r, sub)
    val sh = menu_sub_height(sub, RowsForMouse)
    var sx: Px = 0;
    var sy: PxSum = 0;
    var sw: PxSumNat = 0
    val () = menu_sub_pos(MenuVarEditText, sub, mx, my, mw, sw_meas, w, h, sx, sy, sw, RowsForMouse)
    val w_ok =
        if sw_meas <= arith_sub(w, 8) then
            sw >= sw_meas
        else
            sw <= arith_sub(w, 8)
in
    sx >= 4
        andalso arith_add(sx, sw) <= arith_sub(w, 4)
        andalso sy >= 4
        andalso arith_add(sy, sh) <= arith_sub(h, 4)
        andalso w_ok
end

fun chk_sub_one(fnt: !Font, r: !Rend, sub: SubmenuL1): bool = let
    val sw = menu_sub_measure_width(fnt, r, sub)
    val rows_ok = chk_sub_rows_m(menu_sub_count(sub), fnt, r, sub, sw, 0)
    val vp1 = chk_sub_vp_one(fnt, r, sub, 4, 40, 640, 480)
    val vp2 = chk_sub_vp_one(fnt, r, sub, 500, 300, 1100, 720)
    val vp3 = chk_sub_vp_one(fnt, r, sub, 1820, 1000, 1920, 1080)
in
    rows_ok andalso vp1 andalso vp2 andalso vp3
end

fun chk_fit_sized(fnt: !Font, r: !Rend, s: string, slen: Sz, max_w: UiLen): bool = let
    val fit_n = ui_fit_str_bytes(fnt, r, c_str_ptr(s), slen, max_w)
    val fw = (
        if fit_n > 0 then
            font_width(fnt, r, c_str_ptr(s), fit_n)
        else
            0
    ): PxNat
in
    fit_n >= 0 andalso fit_n <= slen andalso fw <= max_w
end

(* A string too long to be a size (os/cstr.sats) fails the check. *)
fun chk_fit_one(fnt: !Font, r: !Rend, s: string, max_w: UiLen): bool =
    case+ strlen_of(s) of
    | ~StrlenFits(slen) => chk_fit_sized(fnt, r, s, slen, max_w)
    | ~StrlenTooLong() => false

fun chk_fit_str_all_w(fnt: !Font, r: !Rend, s: string): bool =
    chk_fit_one(fnt, r, s, 0)
        andalso chk_fit_one(fnt, r, s, 1)
        andalso chk_fit_one(fnt, r, s, 8)
        andalso chk_fit_one(fnt, r, s, 20)
        andalso chk_fit_one(fnt, r, s, 40)
        andalso chk_fit_one(fnt, r, s, 72)
        andalso chk_fit_one(fnt, r, s, 120)
        andalso chk_fit_one(fnt, r, s, 200)

(* 21 - rem tabs in a bar 800 wide, for rem from 20 down. *)
fun chk_tabs_width_m{n:nat | n <= 20} .<n>. (rem: int(n), fnt: !Font, r: !Rend): bool =
    if rem = 0 then
        true
    else let
        val tw = tab_box_w(800, arith_sub(21, rem))
        val text_w = arith_sub(tw, arith_add(8, 26))
        val title = "Çok Uzun Türkçe Sekme Başlığı Örneği.md"
        val ell_w = font_width(fnt, r, c_str_ptr("…"), 3)
        val fit_ok =
            case+ strlen_of(title) of
            | ~StrlenFits(tlen) =>
                if text_w > ell_w then let
                    val fit_n =
                        ui_fit_str_bytes(fnt, r, c_str_ptr(title), tlen, arith_sub(text_w, ell_w))
                    val fw =
                        if fit_n > 0 then
                            font_width(fnt, r, c_str_ptr(title), fit_n)
                        else
                            0
                in
                    sum_at_most(fw, ell_w, text_w)
                end else
                    true
            | ~StrlenTooLong() => false
        (* 8 + text_w <= tw - 22 *)
        val sep_ok = sum_at_most(text_w, 30, tw)
    in
        if fit_ok andalso sep_ok then
            chk_tabs_width_m(rem - 1, fnt, r)
        else
            false
    end

fun chk_span_proof_one{bw,pl,pr:nat | bw <= PX_MAX}(
    bw: int(bw),
    pl: int(pl),
    pr: int(pr)
): bool = let
    val (pf_span | off, cw) = ui_inner_span(bw, pl, pr)
    prval SpanFits() = pf_span
    val dx = ui_align_in_span_of(cw, cw, On)
in
    off >= 0 andalso cw >= 0 andalso sum_at_most(off, cw, bw) andalso dx = 0
end

fun selftest_ui_containment_px(fnt: !Font, r: !Rend, px: FontPx): bool = let
    val () = font_set_px(fnt, px)
    val v_ok =
        chk_var_one(fnt, r, MenuVarEditText)
            andalso chk_var_one(fnt, r, MenuVarImage)
            andalso chk_var_one(fnt, r, MenuVarReadText)
            andalso chk_var_one(fnt, r, MenuVarTreeItem)
            andalso chk_var_one(fnt, r, MenuVarTreeEmpty)
    val s_ok =
        chk_sub_one(fnt, r, SubFormat)
            andalso chk_sub_one(fnt, r, SubParagraph)
            andalso chk_sub_one(fnt, r, SubInsert)
    val mw = mode_btn_width(fnt, r)
    val m1 = "Düzenle"
    val m2 = "Okuma"
    val mode_ok =
        arith_add(28, arith_add(label_px(fnt, r, m1), 8)) <= mw
            andalso arith_add(28, arith_add(label_px(fnt, r, m2), 8)) <= mw
    val fit_ok =
        chk_fit_str_all_w(fnt, r, "Madde işaretli liste")
            andalso chk_fit_str_all_w(fnt, r, "[x] İşaretli liste")
            andalso chk_fit_str_all_w(fnt, r, "Düz metin olarak yapıştır")
            andalso chk_fit_str_all_w(fnt, r, "Kasayı Değiştir")
            andalso chk_fit_str_all_w(fnt, r, "Çok Uzun Türkçe Sekme Başlığı Örneği")
    val tab_ok = chk_tabs_width_m(20, fnt, r)
    val span_ok =
        chk_span_proof_one(0, 8, 8)
            andalso chk_span_proof_one(10, 8, 8)
            andalso chk_span_proof_one(16, 8, 8)
            andalso chk_span_proof_one(200, 8, 26)
in
    v_ok andalso s_ok andalso mode_ok andalso fit_ok andalso tab_ok andalso span_ok
end

(* The checks of selftest_ui_containment, on a Font with the default face; frees it. *)
fun selftest_ui_containment_on(fnt: Font, r: !Rend, native: bool): natLte(1) = let
    val ok12 = selftest_ui_containment_px(fnt, r, 12)
    val ok14 = selftest_ui_containment_px(fnt, r, 14)
    val ok18 = selftest_ui_containment_px(fnt, r, 18)
    val ok22 = selftest_ui_containment_px(fnt, r, 22)
    val ok26 = selftest_ui_containment_px(fnt, r, 26)
    val ok32 = selftest_ui_containment_px(fnt, r, 32)
    val () = font_close(fnt, r)
in
    if native andalso ok12 andalso ok14 andalso ok18 andalso ok22 andalso ok26 andalso ok32 then
        1
    else
        0
end

fun selftest_ui_containment(pf: !Ingress | r: !Rend): natLte(1) = let
    val fnt = font_open()
    val native = engine_ready(workspace_font_start(pf | fnt))
in
    case+ font_load_default(pf | fnt) of
    | ~FaceLoaded() => selftest_ui_containment_on(fnt, r, native)
    | ~FaceLoadFailed(_) => let
            val () = font_close(fnt, r)
        in
            0
        end
end

implement app_selftest(pf | r, root) = let
    var d1 = buf_make(32)
    val () = buffer_append_string(d1, root)
    val search_ok = selftest_search(pf | d1) = 1 andalso selftest_search_ui(pf | r, root) = 1
    val @(flow_ok, ih, doc, cache, vault, scratch) = selftest_flow(pf | r, root)
    val lp_ok = selftest_live_preview_heading(pf | r)
    val chrome_ok = selftest_tabs(pf | d1)
    val contain_ok = selftest_ui_containment(pf | r)
    val files_ok =
        selftest_files(pf | root) = 1
            andalso editor_fsm_selftest()
            andalso selftest_embed_navigation(pf | root) = 1
            andalso selftest_link_untold(pf | root) = 1
            andalso selftest_invalid_note(pf | root) = 1
            andalso selftest_sidebar_scroll(pf | r, root) = 1
            andalso selftest_name_tip(pf | r, root) = 1
            andalso selftest_touch_menu(pf | r, root) = 1
            andalso selftest_vault_switch(pf | root) = 1
            andalso selftest_session_wait(pf | root) = 1
            andalso selftest_session_place(pf | r, root) = 1
            andalso selftest_open_in_place(pf | root) = 1
            andalso selftest_own_write(pf | root) = 1
            andalso selftest_tab_close(pf | root) = 1
            andalso selftest_tab_delete(pf | root) = 1
            andalso selftest_link_peek(pf | r, root) = 1
            andalso selftest_reading_click(pf | r, root) = 1
            andalso selftest_dialog_fit(pf | r, root) = 1
            andalso selftest_narrow(pf | r, root) = 1
            andalso selftest_sheet(pf | r, root) = 1
            andalso selftest_answer_hold(pf | r, root) = 1
    val nav_ok = selftest_draw(pf | r, doc, cache, vault, scratch)
    val () = buf_free(d1)
in
    selftest_report(
        toggle_of(search_ok),
        toggle_of(flow_ok = 1 andalso lp_ok = 1),
        ih,
        toggle_of(chrome_ok = 1 andalso contain_ok = 1 andalso nav_ok = 1),
        toggle_of(files_ok)
    )
end
