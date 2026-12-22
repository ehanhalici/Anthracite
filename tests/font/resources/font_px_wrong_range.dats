staload "data_font/resources/font.sats"

(* This file must fail at the static boundary: a negative pixel size is no size of a Font. *)
fun negative_px(f: !Font): void = font_set_px_of(f, ~5)
