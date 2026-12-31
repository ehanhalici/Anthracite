(* What the Android window holds (win/win.sats Plat). No header of Android comes with this file. *)
staload "flag.sats"
staload "mem.sats"
staload "foundation/pixel.sats"
staload "foundation/screen_fit.sats"
staload "os/wake.sats"
staload "win/input.sats"
staload "win/event_ring.sats"
staload "win/system_news.sats"
staload "win/touch.sats"
staload "win_android/android_link.sats"
staload "win_android/android_surface.sats"

datatype SelectionName =
    | OfClipboard
    | OfPrimary

datavtype WinRequest =
    ANDROID_REQUEST of SelectionName

(* A selection of this window: it is there, its contents are asked for, or they are there to be read. *)
typedef SelectionPlace = @{
    owned = bool,
    due = bool,
    paste = bool
}

datavtype WinState =
    ANDROID_WIN of @{
        link = AndroidLink,
        surface = Surface,
        ring = EventRing,
        w = PxPos,
        h = PxPos,
        (* the surface the frames go to, which is told of before the program has that size *)
        fit = ScreenFit,
        (* what else ends a wait, besides the messages; ~1 is nothing *)
        wake = Wake,
        running = Toggle,
        (* the Java side is gone *)
        ended = bool,
        clipboard = SelectionPlace,
        primary = SelectionPlace,
        (* what the event taken last is of, and the contents that are to be pasted *)
        told = SelectionName,
        pasted = Option_vt(Buf),
        (* what the event taken last tells, when it is of the kind KindSystem *)
        news = SystemNews,
        touch = TouchState,
        rules = TouchRules,
        text = BufN(KEY_TEXT_BYTES),
        text_n = TypedCount
    }
