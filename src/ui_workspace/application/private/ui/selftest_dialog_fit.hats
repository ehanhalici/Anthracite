(* The settings window and the merge window fit application windows from 800x600 to 4K, at
   small and large font sizes: nothing leaves the window, the left column's rows and
   labels, a control's label beside its buttons, the merge's columns, headings and footer
   buttons all have room. *)
#define FIT_SIZES 8
#define FIT_FONTS 5
macdef FIT_MERGE_SCALE_MAX = 300

fun fit_width(i: natLt(FIT_SIZES)): PxPos =
    case+ i of
    | 0 => 800
    | 1 => 1024
    | 2 => 1280
    | 3 => 1366
    | 4 => 1600
    | 5 => 1920
    | 6 => 2560
    | _ => 3840

fun fit_height(i: natLt(FIT_SIZES)): PxPos =
    case+ i of
    | 0 => 600
    | 1 => 768
    | 2 => 720
    | 3 => 768
    | 4 => 900
    | 5 => 1080
    | 6 => 1440
    | _ => 2160

fun fit_font(i: natLt(FIT_FONTS)): FontPx =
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

fun fit_text(f: !Font, r: !Rend, text: string): PxNat = label_px(f, r, text)

fun fit_check(ok: Toggle, what: string, w: PxPos, h: PxPos, px: FontPx): bool = let
    val () =
        if is_on(ok) then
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
    is_on(ok)
end

fun fit_inside(
    x: SettingsPx,
    y: SettingsPx,
    dw: SettingsPxNat,
    dh: SettingsPxNat,
    w: PxPos,
    h: PxPos
): bool = ige(x, 0) andalso ige(y, 0) andalso sum_at_most(x, dw, w) andalso sum_at_most(y, dh, h)

fun fit_settings_geo(f: !Font, r: !Rend, g: SettingsGeo, w: PxPos, h: PxPos, px: FontPx): bool = let
    val right = arith_add(g.mx, g.dw)
    val inside =
        fit_check(toggle_of(fit_inside(g.mx, g.my, g.dw, g.dh, w, h)), "settings_window", w, h, px)
    val rows = fit_check(
        toggle_of(ile(arith_add(g.cy, arith_mul(g.row_h, SETTINGS_TABS)), arith_add(g.my, g.dh))),
        "settings_column",
        w,
        h,
        px
    )
    val labels = fit_check(
        toggle_of(ile(arith_add(settings_widest_tab(f, r, 0, 0), arith_mul(g.lh, 2)), g.nav_w)),
        "settings_labels",
        w,
        h,
        px
    )
    val content =
        fit_check(toggle_of(ige(g.ch, arith_mul(g.row_h, 3))), "settings_content", w, h, px)
    val control = fit_check(
        toggle_of(gap_at_least(step_minus_x(g), g.cx, fit_text(f, r, "Kaydetme öncesi bekleme"))),
        "settings_control",
        w,
        h,
        px
    )
    val slider = fit_check(
        toggle_of(sum_at_most(g.cx, settings_slider_w(g), right)),
        "settings_slider",
        w,
        h,
        px
    )
    val close =
        fit_check(toggle_of(ile(arith_add(g.close_x, g.btn_h), right)), "settings_close", w, h, px)
in
    inside andalso rows andalso labels andalso content andalso control andalso slider andalso close
end

fun fit_settings(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    w: PxPos,
    h: PxPos,
    font: FontPx
): bool = let
    val () = s.fontpx := font
    val px = settings_font_px(s, w, h)
    val () = font_set_px(f, px)
    val g = settings_geo(f, r, w, h)
in
    fit_settings_geo(f, r, g, w, h, font)
end

fun fit_merge_geo(f: !Font, r: !Rend, g: MergeGeo, w: PxPos, h: PxPos, px: FontPx): bool = let
    val right = arith_add(g.mx, g.dw)
    val inside =
        fit_check(toggle_of(fit_inside(g.mx, g.my, g.dw, g.dh, w, h)), "merge_window", w, h, px)
    val columns =
        fit_check(toggle_of(ile(arith_add(g.x_theirs, g.col_w), right)), "merge_columns", w, h, px)
    val room = fit_check(
        toggle_of(ige(g.col_w, fit_text(f, r, "0123456789ab"))),
        "merge_column_text",
        w,
        h,
        px
    )
    val heads = fit_check(
        toggle_of(sum_at_most(fit_text(f, r, "Dışarıdaki"), arith_mul(MERGE_LINE_PAD, 2), g.col_w)),
        "merge_heading",
        w,
        h,
        px
    )
    val title = fit_check(
        toggle_of(ige(arith_sub(g.apply_x, g.mx), fit_text(f, r, "Dışarıda değişti:"))),
        "merge_title",
        w,
        h,
        px
    )
    val status = fit_check(
        toggle_of(ige(
            arith_sub(g.later_x, arith_add(g.mx, arith_mul(MERGE_PAD, 2))),
            fit_text(f, r, "3 karar bekliyor")
        )),
        "merge_status",
        w,
        h,
        px
    )
    val footer = fit_check(
        toggle_of(ile(arith_add(g.ok_x, g.ok_w), right)
            andalso ile(arith_add(g.later_x, g.later_w), g.ok_x)),
        "merge_footer",
        w,
        h,
        px
    )
    val body = fit_check(
        toggle_of(ige(arith_sub(g.foot_y, g.body_y), arith_mul(g.lh, 3))),
        "merge_body",
        w,
        h,
        px
    )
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
    font: FontPx,
    scale: OptValue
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
    size: natLt(FIT_SIZES),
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

fun selftest_dialog_fit(pf: !Ingress | r: !Rend, root: string): natLte(1) = let
    var s: App_record = selftest_scroll_state(pf | root)
    val f = font_open()
    val native = engine_ready(workspace_font_start(pf | f))
    val () = rend_begin(r, 800, 600)
    val ok = fit_sizes(f, r, s, 0, true)
    val () = println!("event=dialog_fit ok=", ok)
    val () = font_free(f)
    val () = selftest_search_release(s)
in
    if native andalso ok then 1 else 0
end
