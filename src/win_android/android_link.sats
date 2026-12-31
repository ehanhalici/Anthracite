(* The two sockets between the program and its Java side, in one process: messages come over the one
   (win_android/android_message.sats), windows over the other. The environment names both by their numbers. *)
staload "foundation/pixel.sats"
staload "mem.sats"
staload "os_posix/descriptor.sats"
staload "win_android/android_message.sats"
staload "win_android/native_window.sats"

datavtype AndroidLink =
    {m,w:nat} ANDROID_LINK of (FdHeld(m), FdHeld(w) | int(m), int(w), BufN(MESSAGE_BYTES))

datavtype LinkOpening =
    | LinkReady of AndroidLink
    (* logged *)
    | LinkRefused of ()

fun link_open():<1> LinkOpening
fun link_close(link: AndroidLink):<1> void

datavtype LinkNews =
    | NewsTold of Told
    (* nothing waits *)
    | NewsNothing of ()
    (* the Java side is gone: nothing comes any more *)
    | NewsEnd of ()

(* The next message; this does not wait. *)
fun link_next(link: !AndroidLink):<1> LinkNews
(* What a wait for the next message listens to. *)
fun link_listens(link: !AndroidLink):<> Fd

datavtype WindowTaken =
    | {l:agz} WindowTaken of (WindowHeld(l) | ptr(l))
    | WindowMissing of ()

(* The window a ToldSurface was about. *)
fun link_window(link: !AndroidLink):<1> WindowTaken
fun window_release{l:agz}(held: WindowHeld(l) | window: ptr(l)):<!wrt> void
(* The answer to a ToldSurfaceGone: nothing draws into the window any more. *)
fun link_let_go(link: !AndroidLink):<1> void

(* The Java side's half, on its own thread: whether the window of the Surface went into the socket of that number. *)
fun window_give{d:int}(env: ptr, surfaces: int(d), surface: ptr):<1> bool
