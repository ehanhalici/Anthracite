(* The arrow of a compositor that has no cursors to choose from (win_wl/wl_cursor.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "win_wl/wl_client.sats"
staload "win_wl/wl_cursor.sats"

#define NOTHING 0x00000000u
#define EDGE 0xFF000000u
#define INSIDE 0xFFFFFFFFu

(* The arrow is a triangle: its left side runs down from the tip for 16 of the CURSOR_SIDE lengths the square
   is wide, its right side goes down as fast as to the right, and the third leads from (11, 11) back to the
   left. The pixel (x, y) stands at (CURSOR_SIDE * x, CURSOR_SIDE * y) where a length is side long; the edge is
   one length wide. *)
fn arrow_pixel{x,y:nat | x < CURSOR_PIXELS_MAX; y < CURSOR_WORDS_MAX}(
    x: int(x),
    y: int(y),
    side: CursorPixels
):<> uint = let
    val right = CURSOR_SIDE * x
    val down = CURSOR_SIDE * y
    val left_of = down - right
    val above = 176 * side - 11 * down - 5 * right
in
    if left_of < 0 then
        NOTHING
    else if above < 0 then
        NOTHING
    else if right < side then
        EDGE
    else if 2 * left_of < 3 * side then
        EDGE
    else if above < 12 * side then
        EDGE
    else
        INSIDE
end

(* The words from number i on; it stands for the pixel (x, y). *)
fun pixels_drawn
    {w,n,i,x,y:nat | i <= n; n <= w; n <= CURSOR_WORDS_MAX; x < CURSOR_PIXELS_MAX; y <= i}
    .<n-i>.
(
    words: &(@[uint][w]) >> _,
    n: int(n),
    i: int(i),
    x: int(x),
    y: int(y),
    side: CursorPixels
):<!wrt> void =
    if i < n then let
        val () = words.[i] := arrow_pixel(x, y, side)
    in
        if x + 1 < side then
            pixels_drawn(words, n, i + 1, x + 1, y, side)
        else
            pixels_drawn(words, n, i + 1, 0, y + 1, side)
    end else
        ()

implement cursor_draw(words, n, side) = pixels_drawn(words, n, 0, 0, 0, side)
