(* The settings window and the merge window fit application windows from 800x600 to 4K, at
   small and large font sizes: nothing leaves the window, the left column's rows and
   labels, a control's label beside its buttons, the merge's columns, headings and footer
   buttons all have room. *)
#define FIT_SIZES 8
#define FIT_FONTS 5
macdef FIT_MERGE_SCALE_MAX = 300

fun fit_width(i: int): PxPos =
    if ieq(i, 0) then
        800
    else if ieq(i, 1) then
        1024
    else if ieq(i, 2) then
        1280
    else if ieq(i, 3) then
        1366
    else if ieq(i, 4) then
        1600
    else if ieq(i, 5) then
        1920
    else if ieq(i, 6) then
        2560
    else
        3840

fun fit_height(i: int): PxPos =
    if ieq(i, 0) then
        600
    else if ieq(i, 1) then
        768
    else if ieq(i, 2) then
        720
    else if ieq(i, 3) then
        768
    else if ieq(i, 4) then
        900
    else if ieq(i, 5) then
        1080
    else if ieq(i, 6) then
        1440
    else
        2160

fun fit_font(i: int): int =
    if ieq(i, 0) then
        UI_FONT_PX_MIN
    else if ieq(i, 1) then
        18
    else if ieq(i, 2) then
        28
    else if ieq(i, 3) then
        40
    else
        UI_FONT_PX_MAX

fun fit_text(f: !Font, r: !Rend, text: string): int =
    font_width(f, r, c_str_ptr(text), c_strlen(text))

fun fit_check(ok: bool, what: string, w: PxPos, h: PxPos, px: int): bool = let
    val () =
        if ok then
            ()
        else
            println!(
                "event=dialog_fit status=failed check=",
                what,
                " width=",
                w,
                " height=",
                h,
                " font=",
                px
            )
in
    ok
end

fun fit_inside(x: int, y: int, dw: int, dh: int, w: PxPos, h: PxPos): bool =
    ige(x, 0) andalso ige(y, 0) andalso ile(iadd(x, dw), w) andalso ile(iadd(y, dh), h)

fun fit_settings_geo(f: !Font, r: !Rend, g: SettingsGeo, w: PxPos, h: PxPos, px: int): bool = let
    val right = arith_add(g.mx, g.dw)
    val inside = fit_check(fit_inside(g.mx, g.my, g.dw, g.dh, w, h), "settings_window", w, h, px)
    val rows = fit_check(
        ile(arith_add(g.cy, arith_mul(g.row_h, SETTINGS_TABS)), arith_add(g.my, g.dh)),
        "settings_column",
        w,
        h,
        px
    )
    val labels = fit_check(
        ile(arith_add(settings_widest_tab(f, r, 0, 0), arith_mul(g.lh, 2)), g.nav_w),
        "settings_labels",
        w,
        h,
        px
    )
    val content = fit_check(ige(g.ch, arith_mul(g.row_h, 3)), "settings_content", w, h, px)
    val control = fit_check(
        ige(isub(step_minus_x(g), g.cx), fit_text(f, r, "Kaydetme öncesi bekleme")),
        "settings_control",
        w,
        h,
        px
    )
    val slider =
        fit_check(ile(iadd(g.cx, settings_slider_w(g)), right), "settings_slider", w, h, px)
    val close = fit_check(ile(arith_add(g.close_x, g.btn_h), right), "settings_close", w, h, px)
in
    inside andalso rows andalso labels andalso content andalso control andalso slider andalso close
end

fun fit_settings(f: !Font, r: !Rend, s: &App_record >> _, w: PxPos, h: PxPos, font: int): bool = let
    val () = s.fontpx := font
    val px = settings_font_px(s, w, h)
    val () = font_set_px(f, px)
    val g = settings_geo(f, r, w, h)
in
    fit_settings_geo(f, r, g, w, h, font)
end

fun fit_merge_geo(f: !Font, r: !Rend, g: MergeGeo, w: PxPos, h: PxPos, px: int): bool = let
    val right = arith_add(g.mx, g.dw)
    val inside = fit_check(fit_inside(g.mx, g.my, g.dw, g.dh, w, h), "merge_window", w, h, px)
    val columns = fit_check(ile(arith_add(g.x_theirs, g.col_w), right), "merge_columns", w, h, px)
    val room =
        fit_check(ige(g.col_w, fit_text(f, r, "0123456789ab")), "merge_column_text", w, h, px)
    val heads = fit_check(
        ige(g.col_w, iadd(fit_text(f, r, "Dışarıdaki"), arith_mul(MERGE_LINE_PAD, 2))),
        "merge_heading",
        w,
        h,
        px
    )
    val title = fit_check(
        ige(arith_sub(g.apply_x, g.mx), fit_text(f, r, "Dışarıda değişti:")),
        "merge_title",
        w,
        h,
        px
    )
    val status = fit_check(
        ige(
            arith_sub(g.later_x, arith_add(g.mx, arith_mul(MERGE_PAD, 2))),
            fit_text(f, r, "3 karar bekliyor")
        ),
        "merge_status",
        w,
        h,
        px
    )
    val footer = fit_check(
        ile(arith_add(g.ok_x, g.ok_w), right) andalso ile(arith_add(g.later_x, g.later_w), g.ok_x),
        "merge_footer",
        w,
        h,
        px
    )
    val body =
        fit_check(ige(arith_sub(g.foot_y, g.body_y), arith_mul(g.lh, 3)), "merge_body", w, h, px)
in
    inside
        andalso columns
        andalso room
        andalso heads
        andalso title
        andalso status
        andalso footer
        andalso body
end

fun fit_merge(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    w: PxPos,
    h: PxPos,
    font: int,
    scale: int
): bool = let
    val () = s.doc_fontpx := font
    val () = s.run := opt_set(s.run, OptMergeScale, scale)
    val () = font_set_px(f, merge_font_px(s, w))
    val g = merge_geo(f, r, w, h, 3)
in
    fit_merge_geo(f, r, g, w, h, font)
end

fun fit_fonts{k:nat | k <= FIT_FONTS} .<FIT_FONTS-k>. (
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    size: int,
    i: int(k),
    ok: bool
): bool =
    if i >= FIT_FONTS then
        ok
    else let
        val w = fit_width(size)
        val h = fit_height(size)
        val font = fit_font(i)
        val a = fit_settings(f, r, s, w, h, font)
        val b = fit_merge(f, r, s, w, h, font, 150)
        val c = fit_merge(f, r, s, w, h, font, FIT_MERGE_SCALE_MAX)
    in
        fit_fonts(f, r, s, size, i + 1, ok andalso a andalso b andalso c)
    end

fun fit_sizes{k:nat | k <= FIT_SIZES} .<FIT_SIZES-k>. (
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    i: int(k),
    ok: bool
): bool =
    if i >= FIT_SIZES then
        ok
    else let
        val here = fit_fonts(f, r, s, i, 0, true)
    in
        fit_sizes(f, r, s, i + 1, ok andalso here)
    end

fun selftest_dialog_fit(pf: !Ingress | r: !Rend, root: string): int = let
    var s: App_record = selftest_scroll_state(pf | root)
    val f = font_open()
    val native = workspace_font_start(pf | f)
    val () = rend_begin(r, 800, 600)
    val ok = fit_sizes(f, r, s, 0, true)
    val () = println!("event=dialog_fit ok=", ok)
    val () = font_free(f)
    val () = selftest_search_release(s)
in
    if native andalso ok then 1 else 0
end
