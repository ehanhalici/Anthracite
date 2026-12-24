(* What the X11 window holds (win/win.sats Plat). No X11 header comes with this file: the whole program
   sees it through Plat, the calls are in win_x11/x11.sats. *)
staload "flag.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win/input.sats"
staload "win/event_words.sats"
staload "os/wake.sats"
staload SURFACE = "surf_gl_x11/surf_state.sats"

(* What a program asked of this window's selection: who, which selection, in which form, the property
   the answer goes to, and when. *)
typedef SelectionAsk = @{
    requestor = ulint,
    selection = ulint,
    target = ulint,
    property = ulint,
    time = ulint
}

datavtype WinRequest =
    X11_REQUEST of SelectionAsk

datavtype WinState =
    X11_WIN of @{
        dpy = ptr,
        win = ulint,
        surface = $SURFACE.SurfState,
        im = ptr,
        ic = ptr,
        w = PxPos,
        h = PxPos,
        (* what a wait polls *)
        wake = Wake,
        running = Toggle,
        wm = ulint,
        clip = ulint,
        prim = ulint,
        utf8 = ulint,
        targets = ulint,
        prop = ulint,
        png = ulint,
        (* of the event taken last: the bytes its key typed, how many they are, and its
           selection *)
        text = BufN(KEY_TEXT_BYTES),
        text_n = TextCount(KEY_TEXT_BYTES),
        ask = SelectionAsk
    }
