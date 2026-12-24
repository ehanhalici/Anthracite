(* Whether a visual shows the pixels of a frame (gfx_cpu/cpu_ink.sats) as they are. *)
staload "win_x11/x11_picture.sats"

(* Of a visual whose pixels have d bits. *)
datatype VisualFit(d:int) =
    (* red, green and blue in the three lowest bytes of a word, blue the lowest; the highest byte is
       not looked at (24), or the visual's own (32) *)
    | {d == 24 || d == 32} VisualFits(d)
    | VisualNotTrueColor(d)
    | VisualOtherDepth(d)
    | VisualOtherColors(d)

fun visual_fit{d:int}(
    reading: PixelReading,
    depth: int(d),
    red: ulint,
    green: ulint,
    blue: ulint
):<> VisualFit(d)
