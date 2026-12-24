(* Which visuals show the pixels of a frame as they are (surf_cpu_x11/cpu_visual.sats): the kind, every
   depth a server may have, and the bits of the colours. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "win_x11/x11_picture.sats"
staload "surf_cpu_x11/cpu_visual.sats"

fn is_fit{d:int}(fit: VisualFit(d)): bool =
    case+ fit of
    | VisualFits() => true
    | VisualNotTrueColor() => false
    | VisualOtherDepth() => false
    | VisualOtherColors() => false

fn is_not_true_color{d:int}(fit: VisualFit(d)): bool =
    case+ fit of
    | VisualNotTrueColor() => true
    | VisualFits() => false
    | VisualOtherDepth() => false
    | VisualOtherColors() => false

fn is_other_depth{d:int}(fit: VisualFit(d)): bool =
    case+ fit of
    | VisualOtherDepth() => true
    | VisualFits() => false
    | VisualNotTrueColor() => false
    | VisualOtherColors() => false

fn is_other_colors{d:int}(fit: VisualFit(d)): bool =
    case+ fit of
    | VisualOtherColors() => true
    | VisualFits() => false
    | VisualNotTrueColor() => false
    | VisualOtherDepth() => false

(* One failed check, named. *)
fn check(what: string, ok: bool): [x:nat | x <= 1] int(x) = let
    val () =
        if ok then
            ()
        else
            println!("event=check status=failed what=", what)
in
    test_miss(ok)
end

(* The depths no int of X stops short of, 24 and 32 among them: the others are told as such. *)
fun depths_wrong{d:int | ~2 <= d; d <= 40} .<40-d>. (d: int(d), wrong: Nat): Nat = let
    val fit = visual_fit(PixelTrueColor(), d, 0xFF0000UL, 0xFF00UL, 0xFFUL)
    val wanted = (if d = 24 then true else d = 32): bool
    val ok = (
        if wanted then
            is_fit(fit)
        else
            is_other_depth(fit)
    ): bool
    val wrong = wrong + check("depth", ok)
in
    if d < 40 then
        depths_wrong(d + 1, wrong)
    else
        wrong
end

fn colors(depth: [d:int | d == 24 || d == 32] int(d), red: ulint, green: ulint, blue: ulint): bool =
    is_other_colors(visual_fit(PixelTrueColor(), depth, red, green, blue))

implement main() = let
    val kind = check(
        "table_of_colors",
        is_not_true_color(visual_fit(PixelOther(), 24, 0xFF0000UL, 0xFF00UL, 0xFFUL))
    )
    val shades = check("shades", is_not_true_color(visual_fit(PixelOther(), 8, 0UL, 0UL, 0UL)))
    val swapped = check("red_and_blue_swapped", colors(24, 0xFFUL, 0xFF00UL, 0xFF0000UL))
    val red = check("red_elsewhere", colors(32, 0xFF000000UL, 0xFF00UL, 0xFFUL))
    val green = check("green_elsewhere", colors(32, 0xFF0000UL, 0x3FC00UL, 0xFFUL))
    val blue = check("blue_wider", colors(24, 0xFF0000UL, 0xFF00UL, 0x1FFUL))
    val ten = check("ten_bits_a_color", colors(32, 0x3FF00000UL, 0xFFC00UL, 0x3FFUL))
    val none = check("no_bits", colors(24, 0UL, 0UL, 0UL))
    val wrong = depths_wrong(~2, 0) + kind + shades + swapped + red + green + blue + ten + none
    val () = println!("event=cpu_visual_contracts wrong=", wrong)
in
    if wrong = 0 then 0 else 1
end
