#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/utf8_encoding.hats"

staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/cstr.sats"
staload "core_platform/input.sats"
staload "core_platform/platform.sats"
staload "core_render/render.sats"
staload "core_render/gl.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_draw.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tree/ui_tree.sats"
staload "ui_workspace/commands/ui_menu.sats"

staload "ui_workspace/widgets/ui_widgets.sats"

fun menu_item_y(base_y: int, idx: int): int = iadd(base_y, imul(idx, UI_MENU_ITEM_HEIGHT))

fun draw_menu_text_items(f: !Font, r: !Rend, menux: int, menuy: int, mw: int): void = let
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, text_row(TextCut)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Kes",
        Off
    )
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, text_row(TextCopy)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Kopyala",
        Off
    )
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, text_row(TextPaste)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Yapıştır",
        Off
    )
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, text_row(TextClear)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Biçimlendirmeyi Temizle",
        Off
    )
in
end

fun draw_menu_image_items(f: !Font, r: !Rend, menux: int, menuy: int, mw: int): void = let
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, image_row(ImageCopy)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Görseli Kopyala",
        Off
    )
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, image_row(ImageReveal)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Dosya Konumunu Aç",
        Off
    )
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, image_row(ImageDelete)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Dokümandan Kaldır",
        Off
    )
in
end

fun draw_menu_tree_items(f: !Font, r: !Rend, menux: int, menuy: int, mw: int): void = let
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, tree_row(TreeNewFile)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Yeni Dosya Oluştur",
        Off
    )
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, tree_row(TreeNewFolder)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Yeni Klasör Oluştur",
        Off
    )
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, tree_row(TreeRename)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Yeniden Adlandır",
        Off
    )
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, tree_row(TreeDelete)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Sil",
        Off
    )
in
end

implement draw_menu(f, r, menu, menux, menuy, menuw) = let
    val n =
        if is_menu_text(menu) then
            4
        else if is_menu_image(menu) then
            3
        else if is_menu_filetree(menu) then
            4
        else
            0
    val mw = if igt(menuw, 0) then menuw else UI_MENU_WIDTH
    val mh = imul(n, UI_MENU_ITEM_HEIGHT)
    val () =
        if igt(n, 0) then
            ui_pane_begin(r, menux, menuy, mw, mh, col_menu_pane())
        else
            ()
in
    if is_menu_text(menu) then
        draw_menu_text_items(f, r, menux, menuy, mw)
    else if is_menu_image(menu) then
        draw_menu_image_items(f, r, menux, menuy, mw)
    else if is_menu_filetree(menu) then
        draw_menu_tree_items(f, r, menux, menuy, mw)
    else
        ()
end

fun var_sep_before(mv: MenuVariant, i: int): Toggle =
    case+ mv of
    | MenuVarEditText() => toggle_of(ieq(i, 2) orelse ieq(i, 5))
    | MenuVarTreeItem() => toggle_of(ieq(i, 4))
    | MenuVarImage() => Off
    | MenuVarReadText() => Off
    | MenuVarTreeEmpty() => Off
    | MenuVarSort() => toggle_of(ieq(i, 2) orelse ieq(i, 4))

fun sub_sep_before(sub: SubmenuL1, i: int): Toggle =
    case+ sub of
    | SubParagraph() => toggle_of(ieq(i, 3))
    | SubNone() => Off
    | SubFormat() => Off
    | SubInsert() => Off

fun var_sep_count_before(mv: MenuVariant, i: int): [s:nat | s <= 2] int(s) =
    case+ mv of
    | MenuVarEditText() =>
        if ige(i, 5) then
            2
        else if ige(i, 2) then
            1
        else
            0
    | MenuVarTreeItem() => if ige(i, 4) then 1 else 0
    | MenuVarImage() => 0
    | MenuVarReadText() => 0
    | MenuVarTreeEmpty() => 0
    | MenuVarSort() =>
        if ige(i, 4) then
            2
        else if ige(i, 2) then
            1
        else
            0

fun sub_sep_count_before(sub: SubmenuL1, i: int): [s:nat | s <= 1] int(s) =
    case+ sub of
    | SubParagraph() => if ige(i, 3) then 1 else 0
    | SubNone() => 0
    | SubFormat() => 0
    | SubInsert() => 0

implement menu_var_row_y(mv, idx) =
    UI_MENU_PAD_Y + idx * UI_MENU_ITEM_HEIGHT + var_sep_count_before(mv, idx) * UI_MENU_SEP_H

implement menu_sub_row_y(sub, idx) =
    UI_MENU_PAD_Y + idx * UI_MENU_ITEM_HEIGHT + sub_sep_count_before(sub, idx) * UI_MENU_SEP_H

implement menu_var_height(mv) = let
    val n = menu_var_count(mv)
in
    if n > 0 then
        menu_var_row_y(mv, n) + UI_MENU_PAD_Y
    else
        0
end

implement menu_sub_height(sub) = let
    val n = menu_sub_count(sub)
in
    if n > 0 then
        menu_sub_row_y(sub, n) + UI_MENU_PAD_Y
    else
        0
end

fun hit_root_m{rem,i:nat} .<rem>. (
    rem: int(rem),
    mv: MenuVariant,
    my: int,
    i: int(i),
    y: int
): [r:int | r >= ~1; r < i + rem] int(r) =
    if rem = 0 then
        ~1
    else let
        val ry = iadd(my, menu_var_row_y(mv, i))
    in
        if ige(y, ry) andalso ilt(y, iadd(ry, UI_MENU_ITEM_HEIGHT)) then
            i
        else
            hit_root_m(rem - 1, mv, my, i + 1, y)
    end

fun hit_sub_m{rem,i:nat} .<rem>. (
    rem: int(rem),
    sub: SubmenuL1,
    sy: int,
    i: int(i),
    y: int
): [r:int | r >= ~1; r < i + rem] int(r) =
    if rem = 0 then
        ~1
    else let
        val ry = iadd(sy, menu_sub_row_y(sub, i))
    in
        if ige(y, ry) andalso ilt(y, iadd(ry, UI_MENU_ITEM_HEIGHT)) then
            i
        else
            hit_sub_m(rem - 1, sub, sy, i + 1, y)
    end

implement menu_hit_root(mv, mx, my, mw, x, y) = let
    val n = menu_var_count(mv)
in
    if ile(n, 0) orelse ilt(x, mx) orelse ige(x, iadd(mx, mw)) then
        ~1
    else
        hit_root_m(n, mv, my, 0, y)
end

implement menu_hit_sub(sub, sx, sy, sw, x, y) = let
    val n = menu_sub_count(sub)
in
    if ile(n, 0) orelse ilt(x, sx) orelse ige(x, iadd(sx, sw)) then
        ~1
    else
        hit_sub_m(n, sub, sy, 0, y)
end

implement menu_sub_pos(mv, sub, mx, my, mw, sub_w, w, h, sx, sy, sw) = let
    val r_idx = menu_var_row_for_sub(mv, sub)
    val sw_val = imin(imax(40, isub(w, 8)), imax(UI_MENU_SUB_MIN_WIDTH, sub_w))
    val sh = menu_sub_height(sub)
    val right_x = isub(iadd(mx, mw), 4)
    val sx_raw =
        if ile(iadd(right_x, sw_val), isub(w, 4)) then
            right_x
        else
            imax(4, iadd(isub(mx, sw_val), 4))
    val max_sx = imax(4, isub(w, iadd(sw_val, 4)))
    val y_off =
        if r_idx >= 0 then
            isub(menu_var_row_y(mv, r_idx), UI_MENU_PAD_Y)
        else
            0
    val sy_raw = iadd(my, y_off)
    val max_sy = imax(4, isub(h, iadd(sh, 4)))
in
    sx := imax(4, imin(max_sx, sx_raw));
    sy := imax(4, imin(max_sy, sy_raw));
    sw := sw_val
end

implement menu_clamp_root(mv, mx, my, mw, w, h) = let
    val mh = menu_var_height(mv)
    val max_x = imax(4, isub(w, iadd(mw, 4)))
    val max_y = imax(4, isub(h, iadd(mh, 4)))
in
    mx := imax(4, imin(max_x, mx));
    my := imax(4, imin(max_y, my))
end

fun nat_max{a,b:nat}(a: int(a), b: int(b)): [c:nat | c >= a; c >= b] int(c) = if a > b then a else b

fun menu_pad_r(has_sub: Toggle): [p:nat] int(p) =
    if is_on(has_sub) then
        UI_MENU_SUB_PAD_R
    else
        UI_MENU_PAD_R

(* Rows of this menu keep room on the right for a check mark. *)
fun var_has_mark(mv: MenuVariant): Toggle =
    case+ mv of
    | MenuVarSort() => On
    | MenuVarEditText() => Off
    | MenuVarImage() => Off
    | MenuVarReadText() => Off
    | MenuVarTreeItem() => Off
    | MenuVarTreeEmpty() => Off

fun measure_var_w_m{rem,b:nat} .<rem>. (
    rem: int(rem),
    f: !Font,
    r: !Rend,
    mv: MenuVariant,
    i: int,
    best: int(b)
): [w:nat] int(w) =
    if rem = 0 then
        best
    else let
        val lbl = menu_var_label(mv, i)
        val tw = font_width(f, r, c_str_ptr(lbl), c_strlen(lbl))
        val opens_sub = not(is_sub_none(menu_var_submenu(mv, i)))
        val pr = menu_pad_r(toggle_of(opens_sub orelse is_on(var_has_mark(mv))))
        val rw = tw + UI_MENU_PAD_L + pr
    in
        measure_var_w_m(rem - 1, f, r, mv, iadd(i, 1), nat_max(best, rw))
    end

implement menu_var_measure_width(f, r, mv) =
    measure_var_w_m(menu_var_count(mv), f, r, mv, 0, UI_MENU_WIDTH)

fun measure_sub_w_m{rem,b:nat} .<rem>. (
    rem: int(rem),
    f: !Font,
    r: !Rend,
    sub: SubmenuL1,
    i: int,
    best: int(b)
): [w:nat] int(w) =
    if rem = 0 then
        best
    else let
        val lbl = menu_sub_label(sub, i)
        val tw = font_width(f, r, c_str_ptr(lbl), c_strlen(lbl))
        val rw = tw + UI_MENU_PAD_L + UI_MENU_PAD_R
    in
        measure_sub_w_m(rem - 1, f, r, sub, iadd(i, 1), nat_max(best, rw))
    end

implement menu_sub_measure_width(f, r, sub) =
    measure_sub_w_m(menu_sub_count(sub), f, r, sub, 0, UI_MENU_SUB_MIN_WIDTH)

implement menu_compute_width(f, r) = let
    val r1 = nat_max(
        menu_var_measure_width(f, r, MenuVarEditText),
        menu_var_measure_width(f, r, MenuVarImage)
    )
    val r2 = nat_max(r1, menu_var_measure_width(f, r, MenuVarTreeItem))
    val s1 =
        nat_max(menu_sub_measure_width(f, r, SubFormat), menu_sub_measure_width(f, r, SubParagraph))
in
    nat_max(r2, nat_max(s1, menu_sub_measure_width(f, r, SubInsert)))
end

fun draw_menu_row(
    f: !Font,
    r: !Rend,
    px: int,
    iy: int,
    pw: int,
    label: string,
    has_sep: Toggle,
    is_hov: Toggle,
    has_sub: Toggle,
    is_danger: Toggle
): void = let
    val () =
        if is_on(has_sep) then
            ui_divider(r, iadd(px, 10), isub(iy, 5), imax(1, isub(pw, 20)), Horizontal)
        else
            ()
    val pill_col =
        if is_on(is_danger) then
            col_danger_soft()
        else
            col_accent_soft()
    val () =
        if is_on(is_hov) then
            rend_rrect(
                r,
                iadd(px, 6),
                iadd(iy, 2),
                imax(1, isub(pw, 12)),
                isub(UI_MENU_ITEM_HEIGHT, 4),
                6,
                pill_col
            )
        else
            ()
    val tc =
        if is_on(is_danger) then
            col_danger()
        else if is_on(is_hov) then
            col_white()
        else
            col_text()
    val pad_r =
        if is_on(has_sub) then
            UI_MENU_SUB_PAD_R
        else
            UI_MENU_PAD_R
    val () = ui_draw_fitted_text(
        f,
        r,
        px,
        iy,
        pw,
        UI_MENU_ITEM_HEIGHT,
        UI_MENU_PAD_L,
        pad_r,
        Off,
        label,
        tc
    )
in
    if is_on(has_sub) then
        ui_draw_icon(
            f,
            r,
            UI_ICON_CHEVRON_RIGHT,
            isub(iadd(px, pw), 20),
            iadd(iy, idiv(isub(UI_MENU_ITEM_HEIGHT, 8), 2)),
            8,
            if is_on(is_hov) then col_white() else col_muted()
        )
    else
        ()
end

fun var_is_danger(mv: MenuVariant, i: int): Toggle =
    case+ mv of
    | MenuVarTreeItem() => toggle_of(ieq(i, 4))
    | MenuVarImage() => toggle_of(ieq(i, 2))
    | MenuVarEditText() => Off
    | MenuVarReadText() => Off
    | MenuVarTreeEmpty() => Off
    | MenuVarSort() => Off

fun draw_row_mark(f: !Font, r: !Rend, px: int, iy: int, pw: int, marked: Toggle): void =
    if is_on(marked) then
        ui_draw_icon(
            f,
            r,
            UI_ICON_TICK,
            isub(iadd(px, pw), 28),
            iadd(iy, idiv(isub(UI_MENU_ITEM_HEIGHT, 14), 2)),
            14,
            col_text()
        )
    else
        ()

fun draw_root_rows_m{n,i:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    mv: MenuVariant,
    sub: SubmenuL1,
    mx: int,
    my: int,
    mw: int,
    idx: int(i),
    hit_i: int,
    checked: int
): void =
    if left = 0 then
        ()
    else let
        val row_sub = menu_var_submenu(mv, idx)
        val sub_open = not(is_sub_none(sub)) andalso sub_menu_eq(row_sub, sub)
        val iy = iadd(my, menu_var_row_y(mv, idx))
        val () = draw_menu_row(
            f,
            r,
            mx,
            iy,
            mw,
            menu_var_label(mv, idx),
            var_sep_before(mv, idx),
            toggle_of(ieq(hit_i, idx) orelse sub_open),
            toggle_of(not(is_sub_none(row_sub))),
            var_is_danger(mv, idx)
        )
        val () = draw_row_mark(f, r, mx, iy, mw, toggle_of(ieq(checked, idx)))
    in
        draw_root_rows_m(left - 1, f, r, mv, sub, mx, my, mw, idx + 1, hit_i, checked)
    end

fun draw_sub_rows_m{n,i:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    sub: SubmenuL1,
    sx: int,
    sy: int,
    sw: int,
    idx: int(i),
    hit_i: int
): void =
    if left = 0 then
        ()
    else let
        val iy = iadd(sy, menu_sub_row_y(sub, idx))
        val () = draw_menu_row(
            f,
            r,
            sx,
            iy,
            sw,
            menu_sub_label(sub, idx),
            sub_sep_before(sub, idx),
            toggle_of(ieq(hit_i, idx)),
            Off,
            Off
        )
    in
        draw_sub_rows_m(left - 1, f, r, sub, sx, sy, sw, idx + 1, hit_i)
    end

implement draw_menu_v2(f, r, mv, sub, mx, my, mw, sx, sy, sw, hx, hy, checked) = let
    val n = menu_var_count(mv)
    val mh = menu_var_height(mv)
    val hit_r = menu_hit_root(mv, mx, my, mw, hx, hy)
    val () =
        if igt(n, 0) then (
            ui_pane_begin(r, mx, my, mw, mh, col_menu());
            draw_root_rows_m(n, f, r, mv, sub, mx, my, mw, 0, hit_r, checked)
        ) else
            ()
    val sn = menu_sub_count(sub)
    val sh = menu_sub_height(sub)
    val hit_s = menu_hit_sub(sub, sx, sy, sw, hx, hy)
in
    if igt(sn, 0) then (
        ui_pane_begin(r, sx, sy, sw, sh, col_menu());
        draw_sub_rows_m(sn, f, r, sub, sx, sy, sw, 0, hit_s)
    ) else
        ()
end

implement draw_prompt(f, r, b, sel, prompt) =
    if is_prompt_newfile(prompt) orelse is_prompt_newfolder(prompt) then let
        val title =
            if is_prompt_newfile(prompt) then
                "Yeni Dosya:"
            else
                "Yeni Klasör:"
        val () = ui_pane_begin(r, 12, 68, 256, 56, col_menu())
        val () = draw_s(f, r, 18, 72, title, col_accent_hi())
        val caret = edit_line_caret(b, sel)
        val mark = edit_line_mark(b, sel)
        val () = ui_line_edit_draw(f, r, 16, 92, 248, 26, b, caret, mark, On, "İsim girin...")
    in
    end else
        seen_buf(b) (* only the new-file and new-folder prompts draw a box; for any other kind b is merely borrowed *)
