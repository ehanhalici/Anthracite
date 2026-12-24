(* What drawing with the processor in an X11 window holds besides the window. Nothing of it is the
   server's: the visual and the graphics context are the screen's own. *)
staload "flag.sats"

(* The window has the default visual of the screen, which shows the pixels of a frame as they are. *)
datavtype SurfConfig =
    CPU_CONFIG of ()

datavtype SurfState =
    (* On when the server threw away some of what the window showed. Only the rows that changed are sent, so
       all of the next frame is due then. *)
    CPU_SURFACE of Toggle
