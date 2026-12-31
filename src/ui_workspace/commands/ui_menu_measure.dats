#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "flag.sats"
staload "os/cstr.sats"
staload "gfx/gfx.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_draw.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/commands/ui_menu.sats"
staload "foundation/pixel.sats"

(* A label's width is a screen coordinate (font_width), so a row's width, the label plus its paddings,
   is a sum of screen coordinates. *)

(* A label too long to be a size (os/cstr.sats) takes no width. *)
fn label_px(f: !Font, r: !Rend, text: string):<1> PxNat =
    case+ strlen_of(text) of
    | ~StrlenFits(n) => font_width(f, r, c_str_ptr(text), n)
    | ~StrlenTooLong() => 0

fn nat_max{a,b:nat}(a: int(a), b: int(b)):<> [c:nat | c >= a; c >= b; c == a || c == b] int(c) =
    if a > b then a else b

fn menu_pad_r(has_sub: Toggle):<1> [p:nat | p <= 36] int(p) =
    if is_on(has_sub) then
        UI_MENU_SUB_PAD_R
    else
        UI_MENU_PAD_R

(* Rows of this menu keep room on the right for a check mark. *)
fn var_has_mark(mv: MenuVariant):<> Toggle =
    case+ mv of
    | MenuVarSort() => On
    | MenuVarEditText() => Off
    | MenuVarImage() => Off
    | MenuVarReadText() => Off
    | MenuVarTreeItem() => Off
    | MenuVarTreeEmpty() => Off
    | MenuVarNote() => Off
    | MenuVarProgram() => Off

fun measure_var_w_m
    {n:nat | n <= MENU_ROWS_MAX}
    {rem,b,i:nat | rem + i == n; b <= PX_SUM_MAX}
    .<rem>.
(rem: int(rem), f: !Font, r: !Rend, mv: MenuVariantOf(n), i: int(i), best: int(b)):<1> PxSumNat =
    if rem = 0 then
        best
    else let
        val lbl = menu_var_label(mv, i)
        val tw = label_px(f, r, lbl)
        val opens_sub = not(is_sub_none(menu_var_submenu(mv, i)))
        val pr = menu_pad_r(toggle_of(opens_sub orelse is_on(var_has_mark(mv))))
        val rw = tw + UI_MENU_PAD_L + pr
    in
        measure_var_w_m(rem - 1, f, r, mv, i + 1, nat_max(best, rw))
    end

implement menu_var_measure_width(f, r, mv) =
    measure_var_w_m(menu_var_count(mv), f, r, mv, 0, UI_MENU_WIDTH)

fun measure_sub_w_m
    {n:nat | n <= MENU_ROWS_MAX}
    {rem,b,i:nat | rem + i == n; b <= PX_SUM_MAX}
    .<rem>.
(rem: int(rem), f: !Font, r: !Rend, sub: SubmenuOf(n), i: int(i), best: int(b)):<1> PxSumNat =
    if rem = 0 then
        best
    else let
        val lbl = menu_sub_label(sub, i)
        val tw = label_px(f, r, lbl)
        val rw = tw + UI_MENU_PAD_L + UI_MENU_PAD_R
    in
        measure_sub_w_m(rem - 1, f, r, sub, i + 1, nat_max(best, rw))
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
