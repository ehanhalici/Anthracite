%{#
#include <stdio.h>
#include <stdlib.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
#include <dirent.h>

static inline void anth_errno_clear(void) { errno = 0; }
static char anth_selftest_dir[32];
static inline void *anth_selftest_dir_cell(void) { return anth_selftest_dir; }
%}

(* The file calls of a POSIX system, as they answer: the files_*.dats of this directory read each answer
   once and nobody else imports this face. *)
staload "os_posix/descriptor.sats"

(* Why the last call failed (errno.h): read right after it, once, and only when it did. *)
macdef errno_now = $extval(int, "errno")

(* readdir names its end and a failure with the same answer; only errno, 0 before the call, tells them
   apart. The one assignment to errno. *)
fun errno_clear():<!wrt> void = "mac#anth_errno_clear"

macdef EINTR = $extval(int, "EINTR")
macdef ENOENT = $extval(int, "ENOENT")
macdef ENOTDIR = $extval(int, "ENOTDIR")

(* How a file is opened (fcntl.h). *)
macdef O_RDONLY = $extval(uint, "O_RDONLY")
macdef O_WRONLY = $extval(uint, "O_WRONLY")
macdef O_CREAT = $extval(uint, "O_CREAT")
macdef O_TRUNC = $extval(uint, "O_TRUNC")
macdef O_EXCL = $extval(uint, "O_EXCL")
macdef O_DIRECTORY = $extval(uint, "O_DIRECTORY")
macdef O_NOFOLLOW = $extval(uint, "O_NOFOLLOW")
macdef O_CLOEXEC = $extval(uint, "O_CLOEXEC")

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

(* The fields of struct timespec and struct stat that are read (sys/stat.h): C widens each to the type
   named here, whatever width the system gives it. Of a Wide nothing is claimed but that a long long
   holds it. *)
typedef Wide = [v:int | ~9223372036854775808 <= v; v <= 9223372036854775807] llint(v)

typedef TimeSpec = $extype_struct "struct timespec" of {
    tv_sec = Wide,
    tv_nsec = Wide
}

typedef FileStat = $extype_struct "struct stat" of {
    st_mode = uint,
    st_size = Wide,
    st_dev = ullint,
    st_ino = ullint,
    st_mtim = TimeSpec
}

(* The bits of st_mode that tell the kind of a file, and a directory's. *)
macdef S_IFMT = $extval(uint, "S_IFMT")
macdef S_IFDIR = $extval(uint, "S_IFDIR")
macdef S_IFREG = $extval(uint, "S_IFREG")
(* access: whether there is anything at the path. *)
macdef F_OK = $extval(int, "F_OK")

(* What path names, with symbolic links followed: st is written when the answer is 0, and only then. *)
fun os_stat(
    path: string,
    st: &FileStat? >> opt(FileStat, r == 0)
):<!wrt> #[r:int] int(r) = "mac#stat"
(* The same of path itself, a symbolic link or not. *)
fun os_lstat(
    path: string,
    st: &FileStat? >> opt(FileStat, r == 0)
):<!wrt> #[r:int] int(r) = "mac#lstat"
fun os_access(path: string, mode: int):<!ref> int = "mac#access"
fun os_mkdir(path: string, mode: uint):<!wrt> int = "mac#mkdir"
(* The first n bytes of what the symbolic link at path names, without following it: below 0 when
   path is no symbolic link. *)
fun os_readlink(path: string, dst: ptr, n: size_t):<!wrt> ssize_t = "mac#readlink"
(* dst when the path of the working directory fits the n bytes there, its NUL among them; else NULL. *)
fun os_getcwd(dst: ptr, n: size_t):<!wrt> [l:agez] ptr(l) = "mac#getcwd"

(* ---- Directories (dirent.h) ---- *)

(* The descriptor that stands for the working directory: a path beside it stands for itself. *)
macdef AT_FDCWD = $extval(int, "AT_FDCWD")
(* unlinkat: the entry is a directory. *)
macdef AT_REMOVEDIR = $extval(int, "AT_REMOVEDIR")

(* An entry of an open directory by its name: the directory's descriptor, the name and the flags. *)
fun os_openat(
    pf: !unit_v >> option_v(FdHeld(d), d >= 0) | dir: int,
    name: string,
    flags: uint
):<!wrt> #[d:int] int(d) = "mac#openat"
fun os_unlinkat(dir: int, name: string, flags: int):<!wrt> int = "mac#unlinkat"

(* The listing of the directory at path; NULL when there is none. *)
fun os_opendir(path: string):<!wrt> [l:agez] ptr(l) = "mac#opendir"
(* The listing of an open directory's descriptor, which it then owns; without one (NULL) the descriptor is
   the caller's still. *)
fun os_fdopendir{d:nat}(
    pf: !FdHeld(d) >> option_v(FdHeld(d), l == null) | fd: int(d)
):<!wrt> #[l:agez] ptr(l) = "mac#fdopendir"
fun os_dirfd(d: ptr):<> int = "mac#dirfd"
fun os_closedir(d: ptr):<!wrt> int = "mac#closedir"

(* The fields of struct dirent that are read. POSIX names d_name; d_type is in the struct of Linux, the
   BSDs and macOS even when no more than POSIX is asked of the header, and saves a stat of every entry. *)
typedef DirRecord = $extype_struct "struct dirent" of {
    d_type = uint,
    d_name = string
}

(* The values of d_type that are asked for, as the same systems' dirent.h numbers them; it hides the names
   when no more than POSIX is asked of it. *)
macdef DT_UNKNOWN = 0u
macdef DT_DIR = 4u

(* The record is the listing's own: lent until it is given back, before the next call. *)
viewdef DirRecordLent(l:addr) = (DirRecord @ l, DirRecord @ l -<lin,prf> void)

(* The next entry of a listing, or NULL: its end, or a failure (errno_clear). *)
fun os_readdir(
    pf: !unit_v >> option_v(DirRecordLent(l), l > null) | d: ptr
):<!wrt> #[l:agez] ptr(l) = "mac#readdir"

(* ---- The directory of a self test ---- *)

(* The six X at the end of the C string at template become what makes it the name of a new directory, open
   to its owner alone; the path is answered again, NULL when none could be made. *)
fun os_mkdtemp(template: ptr):<!wrt> Stropt0 = "mac#mkdtemp"
fun os_setenv(name: string, value: string, overwrite: int):<!wrt> int = "mac#setenv"
(* What the process runs when it exits. *)
fun os_atexit(f: () -<fun1> void):<!wrt> int = "mac#atexit"

(* The bytes that hold the path of the directory to remove at exit, a C string (empty: none). A function
   that runs at exit is told nothing, so the path stands in static storage; it is lent for a scope. Each
   importer has a cell of its own: files_selftest.dats alone asks for it. *)
stadef SELFTEST_DIR_BYTES = 32

macdef SELFTEST_DIR_BYTES = 32

viewdef SelftestDirLent(l:addr) =
    (array_v(byte, l, SELFTEST_DIR_BYTES), array_v(byte, l, SELFTEST_DIR_BYTES) -<lin,prf> void)

fun selftest_dir_cell():<> [l:agz] (SelftestDirLent(l) | ptr(l)) = "mac#anth_selftest_dir_cell"
