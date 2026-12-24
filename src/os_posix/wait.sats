(* How a window over descriptors (X11, Wayland) waits on a POSIX system. *)
staload "os/wake.sats"
staload "os_posix/descriptor.sats"

(* What a wait listens for at a descriptor. *)
datatype Listening =
    (* bytes to read *)
    | ListenRead
    (* room for bytes to write *)
    | ListenWrite
    | ListenBoth

(* What the last wait found there. *)
datatype News =
    | NewsNone
    (* it can be read or written, as was asked *)
    | NewsReady
    (* the other end closed it, or it broke: what is left can be read, and every later wait on it ends at
       once *)
    | NewsEnded

(* ~1 is a place nothing is listened to at. *)
typedef Listened = @{
    fd = FdRead,
    listening = Listening,
    news = News
}

fun listened(fd: FdRead, listening: Listening):<> Listened

(* From now on a write into a pipe or a socket whose reader is gone fails; it does not end the program any
   more. The programs this one starts are as they always are. *)
fun broken_pipe_watch():<!ref,!wrt> void

(* How many descriptors a window may listen to at once. *)
stadef LISTENED_MAX = 6

(* Sleeps until one of the n descriptors or wake has news or the system asks the program to end
   (os/stop_signal.sats), for at most ms milliseconds, below 0 for as long as it takes: how many have news, 0
   when the program is to end, ~1 when waiting failed. An ask that came before the sleep ends it at once. A
   wake that can have no news any more (it was closed, or it broke) is ~1 afterwards. *)
fun descriptors_listen{ms:int}{n:nat | n <= LISTENED_MAX}(
    listened: &(@[Listened][n]) >> _,
    n: int(n),
    wake: &Wake >> _,
    ms: int(ms)
):<1> [r:int | r >= ~1] int(r)

(* The same for a connection that is only read. *)
fun descriptors_wait{d,ms:int}(
    connection: int(d),
    wake: &Wake >> _,
    ms: int(ms)
):<1> [r:int | r >= ~1] int(r)
