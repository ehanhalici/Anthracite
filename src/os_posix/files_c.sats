%{#
#include "os_posix/files.cats"
%}

(* The file calls of a POSIX system, as they answer: the files_*.dats of this directory read each answer
   once and nobody else imports this face. *)
staload "os_posix/descriptor.sats"

(* Why the last call failed (errno.h): read right after it, once, and only when it did. *)
macdef errno_now = $extval(int, "errno")
macdef EINTR = $extval(int, "EINTR")

(* How a file is opened (fcntl.h). *)
macdef O_RDONLY = $extval(uint, "O_RDONLY")
macdef O_WRONLY = $extval(uint, "O_WRONLY")
macdef O_CREAT = $extval(uint, "O_CREAT")
macdef O_TRUNC = $extval(uint, "O_TRUNC")

(* Opens what path names; the right to the descriptor comes with one, and only then. *)
fun os_open(
    pf: !unit_v >> option_v(FdHeld(d), d >= 0) | path: string,
    flags: uint
):<!wrt> #[d:int] int(d) = "mac#open"
(* The same with O_CREAT among the flags, which asks for the mode of a file that is made. *)
fun os_open_made(
    pf: !unit_v >> option_v(FdHeld(d), d >= 0) | path: string,
    flags: uint,
    mode: uint
):<!wrt> #[d:int] int(d) = "mac#open"
(* The bytes moved, which may be fewer than n; below 0 when the call failed. *)
fun os_read{d:nat}(pf: !FdHeld(d) | fd: int(d), bytes: ptr, n: size_t):<!wrt> ssize_t = "mac#read"
fun os_write{d:nat}(pf: !FdHeld(d) | fd: int(d), bytes: ptr, n: size_t):<!wrt> ssize_t = "mac#write"
fun os_fsync{d:nat}(pf: !FdHeld(d) | fd: int(d)):<!wrt> int = "mac#fsync"
(* The descriptor is gone whatever the answer. *)
fun os_close{d:nat}(pf: FdHeld(d) | fd: int(d)):<!wrt> int = "mac#close"
fun os_rename(from: string, to: string):<!wrt> int = "mac#rename"
fun os_unlink(path: string):<!wrt> int = "mac#unlink"
fun os_rmdir(path: string):<!wrt> int = "mac#rmdir"

fun fs_close(fd: int):<!wrt> void = "mac#anth_close"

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
