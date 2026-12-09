#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/utf8_encoding.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). A row is at
   most 10 (the menu tables), which proves the row offsets; a menu's place and width are screen
   coordinates (Px, PxSum), which prove the sums of pixels. The old draw_menu takes plain ints, so
   its row sums stay checked calls (iadd). *)
#include "foundation/arith_strict.hats"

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
staload "foundation/pixel.sats"

staload "ui_workspace/widgets/ui_widgets.sats"

fun menu_item_y{i:nat | i <= 3}(base_y: int, idx: int(i)): int =
    iadd(base_y, idx * UI_MENU_ITEM_HEIGHT)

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

(* How many rows the context menu of this kind has. *)
fun menu_rows(menu: MenuKind): [n:nat | n <= 4] int(n) =
    if is_menu_text(menu) then
        4
    else if is_menu_image(menu) then
        3
    else if is_menu_filetree(menu) then
        4
    else
        0

(* The menu's own width, or the standard one when none is given. *)
fun menu_width_or(menuw: int): int = if menuw > 0 then menuw else UI_MENU_WIDTH

implement draw_menu(f, r, menu, menux, menuy, menuw) = let
    val n = menu_rows(menu)
    val mw = menu_width_or(menuw)
    val mh = n * UI_MENU_ITEM_HEIGHT
    val () =
        if n > 0 then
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

(* The row offset of a row at most MENU_ROWS_MAX; a later row has the offset of the last. *)
fun var_row_at{i:nat | i <= 10}(mv: MenuVariant, idx: int(i)): [y:nat | y <= 366] int(y) =
    UI_MENU_PAD_Y + idx * UI_MENU_ITEM_HEIGHT + var_sep_count_before(mv, idx) * UI_MENU_SEP_H

fun sub_row_at{i:nat | i <= 10}(sub: SubmenuL1, idx: int(i)): [y:nat | y <= 366] int(y) =
    UI_MENU_PAD_Y + idx * UI_MENU_ITEM_HEIGHT + sub_sep_count_before(sub, idx) * UI_MENU_SEP_H

implement menu_var_row_y(mv, idx) = var_row_at(mv, min(idx, 10))

implement menu_sub_row_y(sub, idx) = sub_row_at(sub, min(idx, 10))

implement menu_var_height(mv) = let
    val n = menu_var_count(mv)
in
    if n > 0 then
        var_row_at(mv, n) + UI_MENU_PAD_Y
    else
        0
end

implement menu_sub_height(sub) = let
    val n = menu_sub_count(sub)
in
    if n > 0 then
        sub_row_at(sub, n) + UI_MENU_PAD_Y
    else
        0
end

fun hit_root_m{rem,i:nat | rem + i <= 10} .<rem>. (
    rem: int(rem),
    mv: MenuVariant,
    my: PxSum,
    i: int(i),
    y: int
): [r:int | r >= ~1; r < i + rem] int(r) =
    if rem = 0 then
        ~1
    else let
        val ry = my + var_row_at(mv, i)
    in
        if ige(y, ry) andalso ilt(y, ry + UI_MENU_ITEM_HEIGHT) then
            i
        else
            hit_root_m(rem - 1, mv, my, i + 1, y)
    end

fun hit_sub_m{rem,i:nat | rem + i <= 10} .<rem>. (
    rem: int(rem),
    sub: SubmenuL1,
    sy: PxSum,
    i: int(i),
    y: int
): [r:int | r >= ~1; r < i + rem] int(r) =
    if rem = 0 then
        ~1
    else let
        val ry = sy + sub_row_at(sub, i)
    in
        if ige(y, ry) andalso ilt(y, ry + UI_MENU_ITEM_HEIGHT) then
            i
        else
            hit_sub_m(rem - 1, sub, sy, i + 1, y)
    end

implement menu_hit_root(mv, mx, my, mw, x, y) = let
    val n = menu_var_count(mv)
in
    if n <= 0 orelse ilt(x, mx) orelse ige(x, mx + mw) then
        ~1
    else
        hit_root_m(n, mv, my, 0, y)
end

implement menu_hit_sub(sub, sx, sy, sw, x, y) = let
    val n = menu_sub_count(sub)
in
    if n <= 0 orelse ilt(x, sx) orelse ige(x, sx + sw) then
        ~1
    else
        hit_sub_m(n, sub, sy, 0, y)
end

(* The submenu's left edge before the screen clamp: beside the root menu when it fits, else
   on the root menu's left. *)
fun sub_left_raw(
    mx: Px,
    mw: PxSumNat,
    sw_val: PxSumNat,
    w: PxPos
): [x:int | ~PX_MAX - 4 <= x; x <= PX_MAX + 4] int(x) = let
    val right_x = mx + mw - 4
in
    if right_x + sw_val <= w - 4 then
        right_x
    else
        max(4, mx - sw_val + 4)
end

(* How far below the root menu's top the row that opens the submenu starts. *)
fun sub_top_offset{r:int | ~1 <= r; r <= 4}(
    mv: MenuVariant,
    r_idx: int(r)
): [y:int | ~8 <= y; y <= 358] int(y) =
    if r_idx >= 0 then
        var_row_at(mv, r_idx) - UI_MENU_PAD_Y
    else
        0

implement menu_sub_pos(mv, sub, mx, my, mw, sub_w, w, h, sx, sy, sw) = let
    val r_idx = menu_var_row_for_sub(mv, sub)
    val sw_val = min(max(40, w - 8), max(UI_MENU_SUB_MIN_WIDTH, sub_w))
    val sh = menu_sub_height(sub)
    val sx_raw = sub_left_raw(mx, mw, sw_val, w)
    val max_sx = max(4, w - (sw_val + 4))
    val sy_raw = my + sub_top_offset(mv, r_idx)
    val max_sy = max(4, h - (sh + 4))
in
    sx := max(4, min(max_sx, sx_raw));
    sy := max(4, min(max_sy, sy_raw));
    sw := sw_val
end

implement menu_clamp_root(mv, mx, my, mw, w, h) = let
    val mh = menu_var_height(mv)
    val max_x = max(4, w - (mw + 4))
    val max_y = max(4, h - (mh + 4))
in
    mx := max(4, min(max_x, mx));
    my := max(4, min(max_y, my))
end

implement menu_fit_width(w, measured) = min(max(40, w - 8), measured)

(* A row's top: a menu's top (PxSum) plus a row offset of the menu tables (<= 366). *)
typedef RowY = [y:int | ~PX_SUM_MAX <= y; y <= PX_SUM_MAX + 366] int(y)

fun draw_menu_row(
    f: !Font,
    r: !Rend,
    px: Px,
    iy: RowY,
    pw: PxSumNat,
    label: string,
    has_sep: Toggle,
    is_hov: Toggle,
    has_sub: Toggle,
    is_danger: Toggle
): void = let
    val () =
        if is_on(has_sep) then
            ui_divider(r, px + 10, iy - 5, max(1, pw - 20), Horizontal)
        else
            ()
    val pill_col =
        if is_on(is_danger) then
            col_danger_soft()
        else
            col_accent_soft()
    val () =
        if is_on(is_hov) then
            rend_rrect(r, px + 6, iy + 2, max(1, pw - 12), UI_MENU_ITEM_HEIGHT - 4, 6, pill_col)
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
            px + pw - 20,
            iy + (UI_MENU_ITEM_HEIGHT - 8) / 2,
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

fun draw_row_mark(f: !Font, r: !Rend, px: Px, iy: RowY, pw: PxSumNat, marked: Toggle): void =
    if is_on(marked) then
        ui_draw_icon(
            f,
            r,
            UI_ICON_TICK,
            px + pw - 28,
            iy + (UI_MENU_ITEM_HEIGHT - 14) / 2,
            14,
            col_text()
        )
    else
        ()

fun draw_root_rows_m{n,i:nat | n + i <= 10} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    mv: MenuVariant,
    sub: SubmenuL1,
    mx: Px,
    my: PxSum,
    mw: PxSumNat,
    idx: int(i),
    hit_i: int,
    checked: int
): void =
    if left = 0 then
        ()
    else let
        val row_sub = menu_var_submenu(mv, idx)
        val sub_open = not(is_sub_none(sub)) andalso sub_menu_eq(row_sub, sub)
        val iy = my + var_row_at(mv, idx)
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

fun draw_sub_rows_m{n,i:nat | n + i <= 10} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    sub: SubmenuL1,
    sx: Px,
    sy: PxSum,
    sw: PxSumNat,
    idx: int(i),
    hit_i: int
): void =
    if left = 0 then
        ()
    else let
        val iy = sy + sub_row_at(sub, idx)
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
        if n > 0 then (
            ui_pane_begin(r, mx, my, mw, mh, col_menu());
            draw_root_rows_m(n, f, r, mv, sub, mx, my, mw, 0, hit_r, checked)
        ) else
            ()
    val sn = menu_sub_count(sub)
    val sh = menu_sub_height(sub)
    val hit_s = menu_hit_sub(sub, sx, sy, sw, hx, hy)
in
    if sn > 0 then (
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
