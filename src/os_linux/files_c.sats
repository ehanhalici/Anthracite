%{#
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/syscall.h>
#include <sys/xattr.h>
#include <linux/fs.h>
#include <linux/stat.h>

/* unistd.h tells of it only past POSIX; the declaration alone, checked by c_bindings.py. */
extern long syscall(long, ...);
%}

(* The file calls only Linux has, as they answer: files_linux.dats reads each answer once and nobody
   else imports this face. *)

(* The reason a call failed, read right after it and nowhere else. *)
macdef errno_now = $extval(int, "errno")
macdef ERANGE = $extval(int, "ERANGE")
macdef EINVAL = $extval(int, "EINVAL")
macdef ENOSYS = $extval(int, "ENOSYS")
(* In the place of a directory's descriptor: the path stands for itself. *)
macdef AT_FDCWD = $extval(int, "AT_FDCWD")

(* Not every C library wraps the two calls below, so they are made by number. A number is a type of its
   own, which only its own call takes. *)
abst@ype StatxNumber = $extype "long"
abst@ype RenameNumber = $extype "long"

macdef SYS_statx = $extval(StatxNumber, "SYS_statx")
macdef SYS_renameat2 = $extval(RenameNumber, "SYS_renameat2")

(* The fields of struct statx (linux/stat.h) that are read. stx_mask says which of them the file system
   filled. *)
typedef StatxTime = $extype_struct "struct statx_timestamp" of {
    tv_sec = llint,
    tv_nsec = uint
}

typedef StatxAnswer = $extype_struct "struct statx" of {
    stx_mask = uint,
    stx_btime = StatxTime
}

macdef STATX_BTIME = $extval(uint, "STATX_BTIME")

(* What path names, with symbolic links followed (flags 0): st is written when the answer is 0, and only
   then. *)
fun os_statx(
    number: StatxNumber,
    dir: int,
    path: string,
    flags: int,
    mask: uint,
    st: &StatxAnswer? >> opt(StatxAnswer, r == 0)
):<!wrt> #[r:int] lint(r) = "mac#syscall"

macdef RENAME_NOREPLACE = $extval(uint, "RENAME_NOREPLACE")
macdef RENAME_EXCHANGE = $extval(uint, "RENAME_EXCHANGE")

(* Two directories, two paths, and the flags. *)
fun os_renameat2(
    number: RenameNumber,
    from: int,
    src: string,
    to: int,
    dst: string,
    flags: uint
):<!wrt> lint = "mac#syscall"

(* The file at src, which is itself meant when it is a symbolic link, has the name dst too: 0, and only when
   nothing had it. *)
fun os_link(src: string, dst: string):<!wrt> int = "mac#link"

(* The record of an extended attribute that keeps a file's creation time: two numbers of 64 bits. *)
typedef BirthRecord = @{
    seconds = llint,
    nanoseconds = [v:int | ~9223372036854775808 <= v; v <= 9223372036854775807] llint(v)
}

(* The bytes the attribute called name holds, at most a record of them written to it; below 0 when there
   is none, or when it is longer than a record (ERANGE). *)
fun os_getxattr(
    path: string,
    name: string,
    record: &BirthRecord >> _,
    size: size_t(sizeof(BirthRecord))
):<!wrt> ssize_t = "mac#getxattr"
(* 0 when the record is kept; with flags 0 the attribute may be there or not. *)
fun os_setxattr(
    path: string,
    name: string,
    record: &BirthRecord,
    size: size_t(sizeof(BirthRecord)),
    flags: int
):<!wrt> int = "mac#setxattr"
