%{#
#include "os_posix/files.cats"
%}

(* The file calls of a POSIX system, as they answer: files_posix.dats reads each answer once and
   nobody else imports this face. *)
fun fs_open_read(path: string):<!wrt> int = "mac#anth_open_read"
fun fs_read(fd: int, buf: ptr, n: int):<!wrt> int = "mac#anth_read"
fun fs_close(fd: int):<!wrt> void = "mac#anth_close"
fun fs_atomic_write(path: string, buf: ptr, n: int):<!wrt> int = "mac#anth_atomic_write"
fun fs_size(path: string):<!ref> int = "mac#anth_size"
fun fs_stat_stamp(
    path: string,
    seconds: &lint >> _,
    nanoseconds: &int >> _,
    length: &lint >> _,
    device: &ullint >> _,
    inode: &ullint >> _
):<!wrt> int = "mac#anth_stat_stamp"
fun fs_isdir(path: string):<!ref> int = "mac#anth_isdir"
fun fs_exists(path: string):<!ref> int = "mac#anth_exists"
fun fs_mkdir(path: string):<!wrt> int = "mac#anth_mkdir"
fun fs_make_temp_dir(dst: ptr, capacity_bytes: int):<!wrt> int = "mac#anth_make_temp_dir"
fun fs_rename(a: string, b: string):<!wrt> int = "mac#rename"
fun fs_unlink(path: string):<!wrt> int = "mac#unlink"
fun fs_rmdir(path: string):<!wrt> int = "mac#rmdir"
(* The first n bytes of what the symbolic link at path names, without following it: below 0 when
   path is no symbolic link. *)
fun os_readlink(path: string, dst: ptr, n: size_t):<!wrt> ssize_t = "mac#readlink"
fun fs_copy_file(src: string, dst: string):<!wrt> int = "mac#anth_copy_file"
fun fs_cwd(dst: ptr, n: int):<!wrt> int = "mac#anth_cwd"

(* An entry of an open directory by its name: the directory's descriptor (AT_FDCWD: the path stands for
   itself), the name and the flags. *)
fun os_openat(dir: int, name: string, flags: int):<!wrt> int = "mac#openat"
fun os_unlinkat(dir: int, name: string, flags: int):<!wrt> int = "mac#unlinkat"
(* The listing of an open directory's descriptor, which it then owns; the_null_ptr when there is none,
   and the descriptor is the caller's still. *)
fun os_fdopendir(fd: int):<!wrt> Ptr0 = "mac#fdopendir"
fun os_dirfd(d: ptr):<> int = "mac#dirfd"
fun fs_opendir(path: string, absent: &int >> _):<!wrt> Ptr0 = "mac#anth_opendir"
fun fs_closedir(d: ptr):<!wrt> void = "mac#anth_dirclose"
fun fs_readdir(d: ptr, name: ptr, namemax: int, isdir: &int >> _):<!wrt> int = "mac#anth_dirnext"
