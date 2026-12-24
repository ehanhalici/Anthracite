(* What a renderer drawing with the processor holds (gfx/gfx.sats Rend). Not written yet: a program is not
   built with this backend. *)
typedef TexState = [t:nat] int(t)

datavtype RendState =
    REND of ()
