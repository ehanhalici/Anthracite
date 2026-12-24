(* What drawing with the processor in an X11 window holds besides the window. *)
staload "flag.sats"
staload "foundation/pixel.sats"
staload "win_x11/x11_picture.sats"

(* The window has the default visual of the screen, which shows the pixels of a frame as they are. *)
datavtype SurfConfig =
    CPU_CONFIG of ()

(* The last frame as the server has it. *)
datavtype Kept =
    | KeptNone
    | {w,h:int} KeptFrame of Picture(w, h)

datavtype SurfState =
    (* On when the server threw away some of what the window showed: all of the picture is shown again
       then, the rows that did not change too. *)
    CPU_SURFACE of (Toggle, Kept)
