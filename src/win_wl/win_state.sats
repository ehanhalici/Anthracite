(* What a Wayland window holds (win/win.sats Plat). Not written yet: a program is not built with this
   backend. *)
datavtype WinRequest =
    WL_REQUEST of ()

datavtype WinState =
    WL_WIN of ()
