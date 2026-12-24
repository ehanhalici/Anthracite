(* What the Windows window holds (win/win.sats Plat). No header of Windows comes with this file: the whole
   program sees it through Plat, the calls are in win_win32/window_c.sats and win_win32/clipboard_c.sats. *)
staload "flag.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win/input.sats"
staload "os/wake.sats"
#if defined(ANTHRACITE_GFX_CPU)
#then
staload SURFACE = "surf_cpu_win32/surf_state.sats"
#else
staload SURFACE = "surf_dx_win32/surf_state.sats"

#endif
staload "os_win/wide.sats"
staload "win_win32/event_ring.sats"
staload "win_win32/w32_message.sats"

(* What a KindSelReq or a KindSelNotify is about: the clipboard, or the text last selected in this window, which Windows
   does not know of. *)
datatype SelectionName =
    | OfClipboard
    | OfPrimary

datavtype WinRequest =
    W32_REQUEST of SelectionName

(* The selections of this window. What waits here is told before the events of the ring: a copy is of what is selected
   when it is asked for, and a paste goes in before what is typed after it. *)
typedef Selections = @{
    (* this window offers the clipboard, but its text is not there yet: a KindSelReq asks the program for it *)
    clipboard_due = bool,
    (* another program has taken the clipboard: a KindSelClear is due *)
    clipboard_lost = bool,
    (* this window puts something into the clipboard: that the old contents go is no loss *)
    putting = bool,
    primary_owned = bool,
    (* the text of the primary selection is asked for, to be pasted here *)
    primary_due = bool,
    clipboard_paste = bool,
    primary_paste = bool
}

(* What the window function and the program both work on. *)
vtypedef WindowCell = @{
    ring = EventRing,
    surface = $SURFACE.SurfState,
    pointer = PointerState,
    selections = Selections,
    (* the first half of a character that is two units, when the other is still to come; 0 for none *)
    half = Half,
    (* the units a key typed, and the same as UTF-8 *)
    units = BufN(TYPED_BYTES),
    typed = Buf,
    (* the session has ended *)
    ended = bool
}

(* The cell at l while nobody works on it. A call that may run the window function asks for this view
   (win_win32/window_c.sats), and whoever opens the cell has it no more: so the two never work on the cell at once. *)
dataview AtRest(l:addr) =
    AT_REST(l) of (WindowCell @ l)

(* The window at the handle has the address of the cell: until that is taken back the cell stays. *)
absview CellTied(l:addr)

datavtype WinState =
    {l:agz} W32_WIN of (
        AtRest(l), CellTied(l), mfree_gc_v(l) | ptr(l),
        @{
            window = ptr,
            module = ptr,
            class = Wide,
            w = PxPos,
            h = PxPos,
            (* what else ends a wait, besides the messages; null is nothing *)
            wake = Wake,
            running = Toggle,
            (* what the key of the event taken last typed, and how many bytes that is *)
            text = BufN(KEY_TEXT_BYTES),
            text_n = TypedCount,
            (* what the KindSelReq or the KindSelNotify taken last is of *)
            told = SelectionName,
            (* the primary selection as the program gave it to be pasted here *)
            primary = Option_vt(Buf)
        }
    )
