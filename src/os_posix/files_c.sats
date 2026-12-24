%{#
#include "os_posix/files.cats"
%}

(* The file calls of a POSIX system, as they answer: files_posix.dats reads each answer once and
   nobody else imports this face. *)
fun fs_open_read(path: string):<!wrt> int = "mac#anth_open_read"
fun fs_read(fd: int, buf: ptr, n: int):<!wrt> int = "mac#anth_read"
fun fs_close(fd: int):<!wrt> void = "mac#anth_close"
fun fs_atomic_write(path: string, buf: ptr, n: int):<!wrt> int = "mac#anth_atomic_write"

(* The fields of struct timespec and struct stat that are read (sys/stat.h): C widens each to the type
   named here, whatever width the system gives it. Of a Wide nothing is claimed but that a long long
   holds it. *)
typedef Wide = [v:int | ~9223372036854775808 <= v; v <= 9223372036854775807] llint(v)

typedef TimeSpec = $extype_struct "struct timespec" of {
    tv_sec = lint,
    tv_nsec = Wide
}

typedef FileStat = $extype_struct "struct stat" of {
    st_mode = uint,
    st_size = lint,
    st_dev = ullint,
    st_ino = ullint,
    st_mtim = TimeSpec
}

(* The bits of st_mode that tell the kind of a file, and a directory's. *)
macdef S_IFMT = $extval(uint, "S_IFMT")
macdef S_IFDIR = $extval(uint, "S_IFDIR")
(* access: whether there is anything at the path. *)
macdef F_OK = $extval(int, "F_OK")

(* What path names, with symbolic links followed: st is written when the answer is 0, and only then. *)
fun os_stat(
    path: string,
    st: &FileStat? >> opt(FileStat, r == 0)
):<!wrt> #[r:int] int(r) = "mac#stat"
fun os_access(path: string, mode: int):<!ref> int = "mac#access"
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
