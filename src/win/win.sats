(* The window: the one face of the program toward the window system. A Plat is the open window with its
   connection; its state is that of the window backend the program is built with (cmake/Backend.cmake),
   so no call asks which window system there is, and none shows here. Only the backend's own directory
   looks inside a Plat (tools/lint/ats_modules.py).

   win_x11    Xlib
   win_wl     the Wayland protocol, spoken over its socket
   win_win32  the windows of Windows
   win_android  the surface of an Activity, over messages of its Java side *)
staload "win/text_field.sats"
staload "flag.sats"
staload "foundation/instant.sats"
staload "foundation/pixel.sats"
staload "foundation/screen_fit.sats"
staload "os/wake.sats"
#if defined(ANTHRACITE_WIN_WL)
#then
staload STATE = "win_wl/win_state.sats"
#elif defined(ANTHRACITE_WIN_WIN32)
#then
staload STATE = "win_win32/win_state.sats"
#elif defined(ANTHRACITE_WIN_ANDROID)
#then
staload STATE = "win_android/win_state.sats"
#else
staload STATE = "win_x11/win_state.sats"

#endif

vtypedef Plat = $STATE.WinState

(* Why there is no window; the backend has logged the particulars. *)
datatype PlatFault =
    (* no connection to the window system *)
    | PlatNoDisplay
    (* the window system offers nothing the drawing backend can show in *)
    | PlatNoSurface

datavtype PlatOpening =
    | PlatReady of Plat
    | PlatRefused of PlatFault

(* The window, open and ready to be drawn in (gfx/present.sats). *)
fun plat_open():<1> PlatOpening
fun plat_close(p: Plat):<1> void
(* The window size: positive and at most PX_MAX (a resize enters only through
   ingress_next_event, whose resize gate rejects a size outside 1..PX_MAX). The window opens at
   the default size. *)
#define PLAT_DEFAULT_W 1100
#define PLAT_DEFAULT_H 720
fun platform_dimensions(p: !Plat):<> @(PxPos, PxPos)
(* The screen the window lies on, of which it is as large as its last resize said. *)
fun plat_fit(p: !Plat):<> ScreenFit
(* Told of every resize before the next frame begins. *)
fun plat_set_wh(p: !Plat, w: PxPos, h: PxPos):<1> void
fun plat_running(p: !Plat):<!ref> Toggle
fun plat_stop(p: !Plat):<!wrt> void

(* What of mem_live (mem.sats) the window holds for its pictures, whether or not a Rend is open: the last frame on
   Windows, when the processor draws. *)
fun plat_frame_bytes(p: !Plat):<!ref> Nat

(* From now on a wait (ingress_wait, src/ingress/ingress.sats) also ends when wake has something to
   tell (the file change notifications); wake_none changes nothing. *)
fun plat_also_wake(p: !Plat, wake: Wake):<1> void
(* The raw event reads and the wait for events are in win/win_events.sats, a raw face: only
   src/ingress decodes events and waits for them, under the Ingress capability
   (tools/lint/ats_modules.py M005). *)
(* The input method, when the window system has one, is there from now on. *)
fun plat_ensure_im(p: !Plat):<!wrt> void

(* Whether the keyboard is one that has to be shown the text around the caret (win/text_field.sats): plat_field is told of
   it before every frame then, and never otherwise. *)
fun plat_shows_field(p: !Plat):<> bool
fun plat_field(p: !Plat, field: &TextField):<1> void
(* The user pressed where a text can be typed: a keyboard that hides comes up. *)
fun plat_keyboard_up(p: !Plat):<1> void
(* The window goes behind those of the other programs, on a system whose way back leads there (NewsBack); elsewhere it stays. *)
fun plat_go_behind(p: !Plat):<1> void

(* Which selection: the clipboard (copy and paste) or the last selected text, where the window system
   keeps one. *)
datatype Selection =
    | SelClipboard of ()
    | SelPrimary of ()

(* This window offers sel from now on: whoever pastes it asks here (EvSelRequest). *)
fun plat_own(p: !Plat, sel: Selection):<!wrt> void
(* Asks for sel: its bytes come as an event (EvPaste). *)
fun plat_paste(p: !Plat, sel: Selection):<1> void
(* The window system reports this window as the owner of sel (after plat_own). *)
fun plat_owns(p: !Plat, sel: Selection):<!ref> bool
