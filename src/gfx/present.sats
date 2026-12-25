(* The renderer over an open window: how one is opened there and how a frame gets to the screen.
   Implemented by the directory of the chosen drawing and window backend together (the src/surf_ directories). *)
staload "win/win.sats"
staload "gfx/gfx.sats"

(* Why the window cannot be drawn in; the backend has logged the particulars. *)
datatype RendFault =
    (* the graphics card or its driver refused what drawing needs *)
    | RendNoDevice

datavtype RendOpening =
    | RendReady of Rend
    | RendRefused of RendFault

fun rend_open(p: !Plat):<1> RendOpening

(* What the renderer still has after a frame was shown. *)
datatype Presented =
    | PresentedWell
    (* the graphics card was gone and the renderer goes on with another: no Tex made before names a texture any more, and
       the frame has to be drawn again *)
    | PresentedAnew

(* Shows the frame drawn since rend_begin (and flushed) in the window. *)
fun rend_present(r: !Rend, p: !Plat):<1> Presented
