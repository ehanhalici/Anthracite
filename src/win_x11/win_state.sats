(* What the X11 window holds (win/win.sats Plat). No X11 header comes with this file: the whole program
   sees it through Plat, the calls are in win_x11/x11.sats. *)
staload "flag.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win/input.sats"
staload "win/event_words.sats"
staload "win/typing_state.sats"
staload "os/wake.sats"
#if defined(ANTHRACITE_GFX_CPU)
#then
staload SURFACE = "surf_cpu_x11/surf_state.sats"
#else
staload SURFACE = "surf_gl_x11/surf_state.sats"
#endif
staload "win_x11/x11_selection.sats"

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

(* The input method at m and its context at c are there: XCloseIM and XDestroyIC end them, once. *)
absview XimOpen(m:addr)
absview XicOpen(c:addr)

datavtype WinInput =
    (* not asked for yet, or there is none: the program itself makes text of the symbols (win/typing.sats) *)
    | InputNone of ()
    | {m,c:agz} InputOpen of (XimOpen(m), XicOpen(c) | ptr(m), ptr(c))

datavtype WinState =
    X11_WIN of @{
        dpy = ptr,
        win = ulint,
        surface = $SURFACE.SurfState,
        input = WinInput,
        (* the sequence of dead accents that has begun, when there is no input method to keep it *)
        typing = TypingState,
        w = PxPos,
        h = PxPos,
        (* what else ends a wait, besides the connection; ~1 is nothing *)
        wake = Wake,
        running = Toggle,
        wm = ulint,
        clip = ulint,
        prim = ulint,
        prop = ulint,
        forms = FormAtoms,
        (* of the event taken last: the bytes its key typed, how many they are, and its
           selection *)
        text = BufN(KEY_TEXT_BYTES),
        text_n = TextCount(KEY_TEXT_BYTES),
        ask = SelectionAsk
    }
