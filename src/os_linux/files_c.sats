%{#
#include "os_linux/files.cats"
%}

(* The file calls only Linux has, as they answer: files_linux.dats reads each answer once and nobody
   else imports this face. *)
(* Two directories (AT_FDCWD: the paths stand for themselves), two paths, and the flags. *)
fun os_renameat2(
    from: int,
    src: string,
    to: int,
    dst: string,
    flags: uint
):<!wrt> int = "mac#renameat2"
(* The creation time of path: 1 when the file system records one. *)
fun fs_birth(
    path: string,
    seconds: &lint >> _,
    nanoseconds: &int >> _
):<!wrt> int = "mac#anth_stat_birth"
(* The creation time kept in the file's extended attribute: 1 read, 0 not there, ~1 not a
   time record. Set returns 0 when it is kept. *)
fun fs_birth_attr_get(
    path: string,
    seconds: &lint >> _,
    nanoseconds: &int >> _
):<!wrt> [r:int | ~1 <= r; r <= 1] int(r) = "mac#anth_birth_attr_get"
fun fs_birth_attr_set(
    path: string,
    seconds: lint,
    nanoseconds: int
):<!wrt> int = "mac#anth_birth_attr_set"
fun fs_vfs_path(path: string, dst: ptr, dstmax: int):<!wrt> void = "mac#anth_vfs_path"
fun fs_vfs_name(path: string, dst: ptr, dstmax: int):<!wrt> void = "mac#anth_vfs_name"
