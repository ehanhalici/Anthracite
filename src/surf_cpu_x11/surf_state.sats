(* What drawing with the processor in an X11 window holds besides the window. Not written yet: a program is
   not built with this backend. *)
datavtype SurfConfig =
    CPU_CONFIG of ()

datavtype SurfState =
    CPU_SURFACE of ()
