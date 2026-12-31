#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/utf8_encoding.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). A row is at
   most 10 (the menu tables), which proves the row offsets; a menu's place and width are screen
   coordinates (Px, PxSum), which prove the sums of pixels. *)
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/cstr.sats"
staload "win/input.sats"
staload "win/win.sats"
staload "gfx/gfx.sats"
staload "foundation/palette.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_draw.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tree/ui_tree.sats"
staload "ui_workspace/commands/ui_menu.sats"
staload "foundation/pixel.sats"

staload "ui_workspace/widgets/ui_widgets.sats"

fn var_sep_before{n:int}{i:nat | i < n}(mv: MenuVariantOf(n), i: int(i)):<1> Toggle =
    case+ mv of
    | MenuVarEditText() => toggle_of(i = 2 orelse i = 5)
    | MenuVarTreeItem() => toggle_of(i = 4)
    | MenuVarImage() => Off
    | MenuVarReadText() => Off
    | MenuVarTreeEmpty() => Off
    | MenuVarSort() => toggle_of(i = 2 orelse i = 4)
    | MenuVarNote() => Off
    | MenuVarProgram() => Off

fn sub_sep_before{n:int}{i:nat | i < n}(sub: SubmenuOf(n), i: int(i)):<1> Toggle =
    case+ sub of
    | SubParagraph() => toggle_of(i = 3)
    | SubNone() => Off
    | SubFormat() => Off
    | SubInsert() => Off

fn var_sep_count_before{n:int}{i:nat | i <= n}(
    mv: MenuVariantOf(n),
    i: int(i)
):<1> [s:nat | s <= 2] int(s) =
    case+ mv of
    | MenuVarEditText() => if i >= 5 then 2 else if i >= 2 then 1 else 0
    | MenuVarTreeItem() => if i >= 4 then 1 else 0
    | MenuVarImage() => 0
    | MenuVarReadText() => 0
    | MenuVarTreeEmpty() => 0
    | MenuVarSort() => if i >= 4 then 2 else if i >= 2 then 1 else 0
    | MenuVarNote() => 0
    | MenuVarProgram() => 0

fn sub_sep_count_before{n:int}{i:nat | i <= n}(
    sub: SubmenuOf(n),
    i: int(i)
):<1> [s:nat | s <= 1] int(s) =
    case+ sub of
    | SubParagraph() => if i >= 3 then 1 else 0
    | SubNone() => 0
    | SubFormat() => 0
    | SubInsert() => 0

implement menu_row_h(rows) =
    case+ rows of
    | RowsForMouse() => UI_MENU_ITEM_HEIGHT
    | RowsForFinger() => UI_TOUCH_SIZE

(* The rows above the row i. *)
fn rows_above{i:nat | i <= MENU_ROWS_MAX}(
    i: int(i),
    rows: MenuRows
):<> [y:nat | y <= i * UI_TOUCH_SIZE] int(y) =
    case+ rows of
    | RowsForMouse() => i * UI_MENU_ITEM_HEIGHT
    | RowsForFinger() => i * UI_TOUCH_SIZE

implement menu_var_row_y(mv, idx, rows) =
    UI_MENU_PAD_Y + rows_above(idx, rows) + var_sep_count_before(mv, idx) * UI_MENU_SEP_H

implement menu_sub_row_y(sub, idx, rows) =
    UI_MENU_PAD_Y + rows_above(idx, rows) + sub_sep_count_before(sub, idx) * UI_MENU_SEP_H

implement menu_var_height(mv, rows) = menu_var_row_y(mv, menu_var_count(mv), rows) + UI_MENU_PAD_Y

implement menu_sub_height(sub, rows) = let
    val n = menu_sub_count(sub)
in
    if n > 0 then
        menu_sub_row_y(sub, n, rows) + UI_MENU_PAD_Y
    else
        0
end

fun hit_root_m{n:nat | n <= MENU_ROWS_MAX}{rem,i:nat | rem + i == n} .<rem>. (
    rem: int(rem),
    mv: MenuVariantOf(n),
    my: PxSum,
    i: int(i),
    y: PxSum,
    rows: MenuRows
):<1> MenuRowHit(n) =
    if rem = 0 then
        ~1
    else let
        val ry = my + menu_var_row_y(mv, i, rows)
    in
        if y >= ry andalso y < ry + menu_row_h(rows) then
            i
        else
            hit_root_m(rem - 1, mv, my, i + 1, y, rows)
    end

fun hit_sub_m{n:nat | n <= MENU_ROWS_MAX}{rem,i:nat | rem + i == n} .<rem>. (
    rem: int(rem),
    sub: SubmenuOf(n),
    sy: PxSum,
    i: int(i),
    y: PxSum,
    rows: MenuRows
):<1> MenuRowHit(n) =
    if rem = 0 then
        ~1
    else let
        val ry = sy + menu_sub_row_y(sub, i, rows)
    in
        if y >= ry andalso y < ry + menu_row_h(rows) then
            i
        else
            hit_sub_m(rem - 1, sub, sy, i + 1, y, rows)
    end

implement menu_hit_root(mv, mx, my, mw, x, y, rows) = let
    val n = menu_var_count(mv)
in
    if x < mx orelse x >= mx + mw then
        ~1
    else
        hit_root_m(n, mv, my, 0, y, rows)
end

implement menu_hit_sub(sub, sx, sy, sw, x, y, rows) = let
    val n = menu_sub_count(sub)
in
    if n <= 0 orelse x < sx orelse x >= sx + sw then
        ~1
    else
        hit_sub_m(n, sub, sy, 0, y, rows)
end

(* The submenu's left edge before the screen clamp: beside the root menu when it fits, else
   on the root menu's left. *)
fn sub_left_raw(
    mx: Px,
    mw: PxSumNat,
    sw_val: PxSumNat,
    w: PxPos
):<> [x:int | ~PX_MAX - 4 <= x; x <= PX_MAX + 4] int(x) = let
    val right_x = mx + mw - 4
in
    if right_x + sw_val <= w - 4 then
        right_x
    else
        max(4, mx - sw_val + 4)
end

(* How far below the root menu's top the row that opens the submenu starts. *)
fn sub_top_offset{n:nat | n <= MENU_ROWS_MAX}(
    mv: MenuVariantOf(n),
    r_idx: MenuRowHit(n),
    rows: MenuRows
):<1> [y:int | ~8 <= y; y <= 498] int(y) =
    if r_idx >= 0 then
        menu_var_row_y(mv, r_idx, rows) - UI_MENU_PAD_Y
    else
        0

implement menu_sub_pos(mv, sub, mx, my, mw, sub_w, w, h, sx, sy, sw, rows) = let
    val r_idx = menu_var_row_for_sub(mv, sub)
    val sw_val = min(max(40, w - 8), max(UI_MENU_SUB_MIN_WIDTH, sub_w))
    val sh = menu_sub_height(sub, rows)
    val sx_raw = sub_left_raw(mx, mw, sw_val, w)
    val max_sx = max(4, w - (sw_val + 4))
    val sy_raw = my + sub_top_offset(mv, r_idx, rows)
    val max_sy = max(4, h - (sh + 4))
in
    sx := max(4, min(max_sx, sx_raw));
    sy := max(4, min(max_sy, sy_raw));
    sw := sw_val
end

implement menu_clamp_root(mv, mx, my, mw, w, h, rows) = let
    val mh = menu_var_height(mv, rows)
    val max_x = max(4, w - (mw + 4))
    val max_y = max(4, h - (mh + 4))
in
    mx := max(4, min(max_x, mx));
    my := max(4, min(max_y, my))
end

implement menu_fit_width(w, measured) = min(max(40, w - 8), measured)

(* A row's top: a menu's top (PxSum) plus a row offset of the menu tables (<= 506). *)
typedef RowY = [y:int | ~PX_SUM_MAX <= y; y <= PX_SUM_MAX + 506] int(y)

fn draw_menu_row(
    f: !Font,
    r: !Rend,
    px: Px,
    iy: RowY,
    pw: PxSumNat,
    label: string,
    has_sep: Toggle,
    is_hov: Toggle,
    has_sub: Toggle,
    is_danger: Toggle,
    rows: MenuRows
):<1> void = let
    val row_h = menu_row_h(rows)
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
            rend_rrect(r, px + 6, iy + 2, max(1, pw - 12), row_h - 4, 6, pill_col)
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
    val () = ui_draw_fitted_text(f, r, px, iy, pw, row_h, UI_MENU_PAD_L, pad_r, Off, label, tc)
in
    if is_on(has_sub) then
        ui_draw_icon(
            f,
            r,
            UI_ICON_CHEVRON_RIGHT,
            px + pw - 20,
            iy + (row_h - 8) / 2,
            8,
            if is_on(is_hov) then col_white() else col_muted()
        )
    else
        ()
end

fn var_is_danger{n:int}{i:nat | i < n}(mv: MenuVariantOf(n), i: int(i)):<1> Toggle =
    case+ mv of
    | MenuVarTreeItem() => toggle_of(i = 4)
    | MenuVarImage() => toggle_of(i = 2)
    | MenuVarEditText() => Off
    | MenuVarReadText() => Off
    | MenuVarTreeEmpty() => Off
    | MenuVarSort() => Off
    | MenuVarNote() => Off
    | MenuVarProgram() => Off

fn draw_row_mark(
    f: !Font,
    r: !Rend,
    px: Px,
    iy: RowY,
    pw: PxSumNat,
    marked: Toggle,
    rows: MenuRows
):<1> void =
    if is_on(marked) then
        ui_draw_icon(
            f,
            r,
            UI_ICON_TICK,
            px + pw - 28,
            iy + (menu_row_h(rows) - 14) / 2,
            14,
            col_text()
        )
    else
        ()

fun draw_root_rows_m{n:nat | n <= MENU_ROWS_MAX}{m,i:nat | m + i == n} .<m>. (
    left: int(m),
    f: !Font,
    r: !Rend,
    mv: MenuVariantOf(n),
    sub: SubmenuL1,
    mx: Px,
    my: PxSum,
    mw: PxSumNat,
    idx: int(i),
    hit_i: MenuRowHit(n),
    checked: MenuRowHit(n),
    rows: MenuRows
):<1> void =
    if left = 0 then
        ()
    else let
        val row_sub = menu_var_submenu(mv, idx)
        val sub_open = not(is_sub_none(sub)) andalso sub_menu_eq(row_sub, sub)
        val iy = my + menu_var_row_y(mv, idx, rows)
        val () = draw_menu_row(
            f,
            r,
            mx,
            iy,
            mw,
            menu_var_label(mv, idx),
            var_sep_before(mv, idx),
            toggle_of(hit_i = idx orelse sub_open),
            toggle_of(not(is_sub_none(row_sub))),
            var_is_danger(mv, idx),
            rows
        )
        val () = draw_row_mark(f, r, mx, iy, mw, toggle_of(checked = idx), rows)
    in
        draw_root_rows_m(left - 1, f, r, mv, sub, mx, my, mw, idx + 1, hit_i, checked, rows)
    end

fun draw_sub_rows_m{n:nat | n <= MENU_ROWS_MAX}{m,i:nat | m + i == n} .<m>. (
    left: int(m),
    f: !Font,
    r: !Rend,
    sub: SubmenuOf(n),
    sx: Px,
    sy: PxSum,
    sw: PxSumNat,
    idx: int(i),
    hit_i: MenuRowHit(n),
    rows: MenuRows
):<1> void =
    if left = 0 then
        ()
    else let
        val iy = sy + menu_sub_row_y(sub, idx, rows)
        val () = draw_menu_row(
            f,
            r,
            sx,
            iy,
            sw,
            menu_sub_label(sub, idx),
            sub_sep_before(sub, idx),
            toggle_of(hit_i = idx),
            Off,
            Off,
            rows
        )
    in
        draw_sub_rows_m(left - 1, f, r, sub, sx, sy, sw, idx + 1, hit_i, rows)
    end

implement draw_menu_v2(f, r, mv, sub, mx, my, mw, sx, sy, sw, hx, hy, checked, rows) = let
    val n = menu_var_count(mv)
    val mh = menu_var_height(mv, rows)
    val hit_r = menu_hit_root(mv, mx, my, mw, hx, hy, rows)
    val () = ui_pane_begin(r, mx, my, mw, mh, col_menu())
    val () = draw_root_rows_m(n, f, r, mv, sub, mx, my, mw, 0, hit_r, checked, rows)
    val sn = menu_sub_count(sub)
    val sh = menu_sub_height(sub, rows)
    val hit_s = menu_hit_sub(sub, sx, sy, sw, hx, hy, rows)
in
    if sn > 0 then (
        ui_pane_begin(r, sx, sy, sw, sh, col_menu());
        draw_sub_rows_m(sn, f, r, sub, sx, sy, sw, 0, hit_s, rows)
    ) else
        ()
end

implement prompt_box(rows) =
    case+ rows of
    | RowsForMouse() => @{x = 12, y = 68, w = 256, h = 56, field_y = 24, field_h = 26}
    | RowsForFinger() => @{x = 12, y = 68, w = 296, h = 88, field_y = 36, field_h = 48}

implement draw_prompt(f, r, b, sel, prompt, rows) =
    if is_prompt_newfile(prompt) orelse is_prompt_newfolder(prompt) then let
        val title =
            if is_prompt_newfile(prompt) then
                "Yeni Dosya:"
            else
                "Yeni Klasör:"
        val at = prompt_box(rows)
        val () = ui_pane_begin(r, at.x, at.y, at.w, at.h, col_menu())
        val () = draw_s(f, r, at.x + 6, at.y + 4, title, col_accent_hi())
        val caret = edit_line_caret(b, sel)
        val mark = edit_line_mark(b, sel)
        val () = ui_line_edit_draw(
            f,
            r,
            at.x + 4,
            at.y + at.field_y,
            at.w - 8,
            at.field_h,
            b,
            caret,
            mark,
            On,
            "İsim girin..."
        )
    in
    end else
        seen_buf(b) (* only the new-file and new-folder prompts draw a box; for any other kind b is merely borrowed *)
