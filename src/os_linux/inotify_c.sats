%{#
#include <errno.h>
#include <sys/inotify.h>
#include <unistd.h>
%}

(* The Linux file change notifications, the system calls as they are and the bits of sys/inotify.h. *)

(* Why the last call failed (errno.h): read right after it, once, and only when it did. *)
macdef errno_now = $extval(int, "errno")
(* Nothing is at the path, or no directory. *)
macdef ENOENT = $extval(int, "ENOENT")
macdef ENOTDIR = $extval(int, "ENOTDIR")

(* How a descriptor is opened: its reads do not wait, and a program started from this one does not get it. *)
macdef IN_NONBLOCK = $extval(uint, "IN_NONBLOCK")
macdef IN_CLOEXEC = $extval(uint, "IN_CLOEXEC")
(* What a watch asks for, and a record tells. *)
macdef IN_CLOSE_WRITE = $extval(uint, "IN_CLOSE_WRITE")
macdef IN_MOVED_FROM = $extval(uint, "IN_MOVED_FROM")
macdef IN_MOVED_TO = $extval(uint, "IN_MOVED_TO")
macdef IN_CREATE = $extval(uint, "IN_CREATE")
macdef IN_DELETE = $extval(uint, "IN_DELETE")
(* The watched directory itself got another name or place. *)
macdef IN_MOVE_SELF = $extval(uint, "IN_MOVE_SELF")
(* Of a watch alone: nothing but a directory is watched; a symbolic link is itself meant. *)
macdef IN_ONLYDIR = $extval(uint, "IN_ONLYDIR")
macdef IN_DONT_FOLLOW = $extval(uint, "IN_DONT_FOLLOW")
(* Of a record alone: records were dropped, the watch is gone, the name is a directory's. *)
macdef IN_Q_OVERFLOW = $extval(uint, "IN_Q_OVERFLOW")
macdef IN_IGNORED = $extval(uint, "IN_IGNORED")
macdef IN_ISDIR = $extval(uint, "IN_ISDIR")

fun os_inotify_init(flags: int):<!wrt> int = "mac#inotify_init1"
fun os_inotify_add_watch(fd: int, path: string, mask: uint):<!wrt> int = "mac#inotify_add_watch"
fun os_inotify_rm_watch(fd: int, wd: int):<!wrt> int = "mac#inotify_rm_watch"
fun os_read(fd: int, buf: ptr, n: size_t):<!wrt> ssize_t = "mac#read"
fun os_close(fd: int):<!wrt> int = "mac#close"
