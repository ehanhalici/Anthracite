%{#
#include <android/native_window.h>
#include <android/native_window_jni.h>
#include <errno.h>
#include <fcntl.h>
#include <sys/socket.h>
#include <unistd.h>
%}

(* The calls the two sockets to Java are made of, the window that comes over one of them, and the two functions Java
   calls: win_android/android_link.dats and win_android/android_entry.dats alone import this face, and read each answer
   once. *)
staload "os_posix/descriptor.sats"
staload "win_android/native_window.sats"

(* ---- Descriptors ---- *)

macdef F_DUPFD_CLOEXEC = $extval(int, "F_DUPFD_CLOEXEC")

(* A descriptor of this program for what the one at fd names: Java keeps its own. *)
fun os_descriptor_copy(
    pf: !unit_v >> option_v(FdHeld(d), d >= 0) | fd: int,
    command: int,
    least: int
):<!wrt> #[d:int] int(d) = "mac#fcntl"
(* The descriptor is gone whatever the answer. *)
fun os_close{d:nat}(pf: FdHeld(d) | fd: int(d)):<!wrt> int = "mac#close"

(* ---- Messages ---- *)

macdef errno_now = $extval(int, "errno")
macdef EINTR = $extval(int, "EINTR")
macdef EAGAIN = $extval(int, "EAGAIN")

macdef MSG_DONTWAIT = $extval(int, "MSG_DONTWAIT")
(* A peer that is gone answers an error, not SIGPIPE. *)
macdef MSG_NOSIGNAL = $extval(int, "MSG_NOSIGNAL")

(* One message goes to bytes, n of it at most: how many, 0 when the other end is closed, below 0 when there is none. *)
fun os_receive{d:nat}(
    pf: !FdHeld(d) | fd: int(d),
    bytes: ptr,
    n: size_t,
    flags: int
):<!wrt> ssize_t = "mac#recv"
fun os_send_text{d:nat}{n,k:nat | k <= n}(
    pf: !FdHeld(d) | fd: int(d),
    text: string(n),
    k: size_t(k),
    flags: int
):<!wrt> ssize_t = "mac#send"

(* ---- The window ---- *)

(* The bytes of an address. *)
stadef ADDRESS_BYTES = 8

macdef ADDRESS_BYTES = 8

(* The window behind a Surface of Java, or null; env is what Java calls with. *)
fun ANativeWindow_fromSurface(
    env: ptr,
    surface: ptr
):<!wrt> [l:agez] (option_v(WindowHeld(l), l > null) | ptr(l)) = "mac#"
fun ANativeWindow_release{l:agz}(held: WindowHeld(l) | window: ptr(l)):<!wrt> void = "mac#"

(* A window goes to the other end of a socket of this process as its address, a message of its own. The right to it goes
   along when the message went out, and only then. *)
fun os_window_send{d:nat}{l:agz}(
    pf: !FdHeld(d), held: !WindowHeld(l) >> option_v(WindowHeld(l), r != ADDRESS_BYTES) |
    fd: int(d),
    window: &ptr(l),
    n: size_t(ADDRESS_BYTES),
    flags: int
):<!wrt> #[r:int] ssize_t(r) = "mac#send"
(* The window of such a message, when one came; nothing else is ever written into that socket. *)
fun os_window_receive{d:nat}(
    pf: !FdHeld(d), held: !unit_v >> option_v(WindowHeld(l), r == ADDRESS_BYTES) | fd: int(d),
    window: &ptr(null) >> ptr(l),
    n: size_t(ADDRESS_BYTES),
    flags: int
):<!wrt> #[r:int; l:addr | r != ADDRESS_BYTES || l > null] ssize_t(r) = "mac#recv"

(* ---- What Java calls ---- *)

(* The whole run of the program, on a thread Java made for it: the exit status. *)
fun java_run(env: ptr, class: ptr): int = "ext#Java_org_anthracite_Native_run"
(* Hands the window of a Surface to the program, through the descriptor surfaces: 1 when it went out. *)
fun java_give(
    env: ptr,
    class: ptr,
    surfaces: int,
    surface: ptr
): int = "ext#Java_org_anthracite_Native_give"
