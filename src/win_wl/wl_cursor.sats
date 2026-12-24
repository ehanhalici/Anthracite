(* The arrow of a compositor that has no cursors to choose from. *)
staload "win_wl/wl_client.sats"

stadef CURSOR_WORDS_MAX = 36864

(* Draws it into the first n words, rows of side pixels: white with a black edge, its tip at the first pixel,
   and nothing around it. *)
fun cursor_draw{w,n:nat | n <= w; n <= CURSOR_WORDS_MAX}(
    words: &(@[uint][w]) >> _,
    n: int(n),
    side: CursorPixels
):<!wrt> void
