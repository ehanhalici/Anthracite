%{#
#include <sys/inotify.h>
#include <unistd.h>
%}

(* The Linux file change notifications, the system calls as they are. *)
fun os_inotify_init(flags: int):<!wrt> int = "mac#inotify_init1"
fun os_inotify_add_watch(fd: int, path: string, mask: uint):<!wrt> int = "mac#inotify_add_watch"
fun os_inotify_rm_watch(fd: int, wd: int):<!wrt> int = "mac#inotify_rm_watch"
fun os_read(fd: int, buf: ptr, n: size_t):<!wrt> ssize_t = "mac#read"
fun os_close(fd: int):<!wrt> int = "mac#close"
