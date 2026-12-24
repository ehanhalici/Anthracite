%{#
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>

static int anth_lock_descriptor = -1;
static inline int anth_lock_exchange(int fd) { int was = anth_lock_descriptor; anth_lock_descriptor = fd; return was; }
%}

(* The record lock of fcntl on one file, as the system answers: instance_lock_posix.dats alone imports
   this. *)
staload "os_posix/descriptor.sats"

macdef errno_now = $extval(int, "errno")
(* Another process holds the lock: a system may answer with either. *)
macdef EACCES = $extval(int, "EACCES")
macdef EAGAIN = $extval(int, "EAGAIN")
macdef O_CREAT = $extval(uint, "O_CREAT")
macdef O_RDWR = $extval(uint, "O_RDWR")
macdef O_CLOEXEC = $extval(uint, "O_CLOEXEC")
macdef F_SETLK = $extval(int, "F_SETLK")
macdef F_WRLCK = $extval(int, "F_WRLCK")
macdef SEEK_SET = $extval(int, "SEEK_SET")

(* The bytes a lock is asked for (struct flock); its l_pid answers another question, and is not read by this
   one. C narrows each to the width the system gives it. *)
typedef AnyInt = [n:int] int(n)

typedef LockRange = $extype_struct "struct flock" of {
    l_type = AnyInt,
    l_whence = AnyInt,
    l_start = lint,
    l_len = lint
}

fun os_open_lock(
    pf: !unit_v >> option_v(FdHeld(d), d >= 0) | path: string,
    flags: uint,
    mode: uint
):<!wrt> #[d:int] int(d) = "mac#open"
(* F_SETLK: takes the lock and does not wait; below 0 when it is not given. *)
fun os_lock_asked{d:nat}(
    pf: !FdHeld(d) | fd: int(d),
    command: int,
    range: &LockRange
):<!wrt> int = "mac#fcntl"
fun os_ftruncate{d:nat}(pf: !FdHeld(d) | fd: int(d), length: lint):<!wrt> int = "mac#ftruncate"
fun os_getpid():<> int = "mac#getpid"

(* The one descriptor whose lock this process holds, ~1 for none. It stands in static storage: a record lock
   never stands against its own process, so a second question of the process has no other way to learn of
   it. *)
macdef lock_descriptor = $extval(int, "anth_lock_descriptor")

(* What is given goes in and what was there comes out, each with its right. *)
fun lock_exchange{d:int | d >= ~1}(
    pf: !option_v(FdHeld(d), d >= 0) >> option_v(FdHeld(e), e >= 0) | fd: int(d)
):<!wrt> #[e:int] int(e) = "mac#anth_lock_exchange"
