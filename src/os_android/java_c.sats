%{#
#include <errno.h>
#include <fcntl.h>
#include <sys/socket.h>
#include <unistd.h>
%}

(* The calls the way to the Java side is made of: os_android/java_side.dats alone imports this face, and reads each
   answer once. *)
staload "os_posix/descriptor.sats"

macdef F_DUPFD_CLOEXEC = $extval(int, "F_DUPFD_CLOEXEC")

(* A descriptor of this program for what the one at fd names: Java keeps its own. *)
fun os_descriptor_copy(
    pf: !unit_v >> option_v(FdHeld(d), d >= 0) | fd: int,
    command: int,
    least: int
):<!wrt> #[d:int] int(d) = "mac#fcntl"
(* The descriptor is gone whatever the answer. *)
fun os_close{d:nat}(pf: FdHeld(d) | fd: int(d)):<!wrt> int = "mac#close"

macdef errno_now = $extval(int, "errno")
macdef EINTR = $extval(int, "EINTR")

(* A peer that is gone answers an error, not SIGPIPE. *)
macdef MSG_NOSIGNAL = $extval(int, "MSG_NOSIGNAL")
macdef MSG_WAITALL = $extval(int, "MSG_WAITALL")

(* How many of the n bytes went, or came; below 0 when none did. *)
fun os_send{d:nat}(
    pf: !FdHeld(d) | fd: int(d),
    bytes: ptr,
    n: size_t,
    flags: int
):<!wrt> ssize_t = "mac#send"
fun os_receive{d:nat}(
    pf: !FdHeld(d) | fd: int(d),
    bytes: ptr,
    n: size_t,
    flags: int
):<!wrt> ssize_t = "mac#recv"
