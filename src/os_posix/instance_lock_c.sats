%{#
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
%}

(* The lock of fcntl on an open file, as the system answers: instance_lock_posix.dats alone imports this. *)
staload "os_posix/descriptor.sats"

macdef errno_now = $extval(int, "errno")
(* The lock is held already: a system may answer with either. *)
macdef EACCES = $extval(int, "EACCES")
macdef EAGAIN = $extval(int, "EAGAIN")
macdef O_CREAT = $extval(uint, "O_CREAT")
macdef O_RDWR = $extval(uint, "O_RDWR")
macdef O_CLOEXEC = $extval(uint, "O_CLOEXEC")
(* F_OFD_SETLK: takes the lock and does not wait. The lock is the open file's, not the process's as that of
   F_SETLK is, which a process loses when it closes any other descriptor of the file. The command is of
   POSIX.1-2024, and a header asked for no more than POSIX.1-2008 hides its name: the number is Linux's
   (asm-generic/fcntl.h). *)
macdef F_OFD_SETLK = 37
macdef F_WRLCK = $extval(int, "F_WRLCK")
macdef SEEK_SET = $extval(int, "SEEK_SET")

(* The bytes a lock is asked for (struct flock). l_pid has to be 0 for a lock of an open file. C narrows each
   to the width the system gives it. *)
typedef AnyInt = [n:int] int(n)

typedef LockRange = $extype_struct "struct flock" of {
    l_type = AnyInt,
    l_whence = AnyInt,
    l_start = lint,
    l_len = lint,
    l_pid = int(0)
}

fun os_open_lock(
    pf: !unit_v >> option_v(FdHeld(d), d >= 0) | path: string,
    flags: uint,
    mode: uint
):<!wrt> #[d:int] int(d) = "mac#open"
(* Below 0 when the lock is not given. *)
fun os_lock_asked{d:nat}(
    pf: !FdHeld(d) | fd: int(d),
    command: int,
    range: &LockRange
):<!wrt> int = "mac#fcntl"
fun os_ftruncate{d:nat}(pf: !FdHeld(d) | fd: int(d), length: lint):<!wrt> int = "mac#ftruncate"
fun os_getpid():<> int = "mac#getpid"
