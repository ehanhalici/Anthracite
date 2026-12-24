(* How a window over a descriptor (X11, Wayland) waits on a POSIX system. *)
staload "os/wake.sats"

(* Sleeps until the connection has something to read, wake has news or the system asks the program to end
   (os/stop_signal.sats), for at most ms milliseconds, below 0 for as long as it takes: how many of them have
   news, 0 when the program is to end, ~1 when waiting failed. An ask that came before the sleep ends it at
   once. A wake that can have no news any more (it was closed, or it broke) is ~1 afterwards. *)
fun descriptors_wait{d,ms:int}(
    connection: int(d),
    wake: &Wake >> _,
    ms: int(ms)
):<1> [r:int | r >= ~1] int(r)
