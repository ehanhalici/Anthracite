(* What the Windows window holds (win/win.sats Plat). No header of Windows comes with this file: the whole
   program sees it through Plat. *)
datavtype WinRequest =
    W32_REQUEST of ()

datavtype WinState =
    W32_WIN of ()
