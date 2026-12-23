%{#
#include "os/fs.cats"
%}

staload "mem.sats"
staload "data_text/source/text_source.sats"
staload "foundation/doc_pixel.sats"
staload "effect/need.sats"

(* The int (and status) results below are what C hands over: the program reads them only through
   os/fs_buf.sats, which parses each of them once into a typed value; no other file of src calls
   a binding of this face that answers a plain int. *)

(* The one whole-file reader of the program (stat, open, one read, close).
   src/ingress wraps it with the Ingress capability; a caller without the
   capability that still reads (listed in tools/lint/ingress.toml) uses it
   directly. TextFileError carries IngressMissing when the file cannot be stated or
   opened (missing, or a size above 2 GiB), IngressTooLarge when it is larger than
   limit, IngressIoFailed when the read fails or is short. *)
fun text_file_read(path: string):<1> TextFileResult
fun text_file_read_max{l:int}(path: string, limit: int(l)):<1> TextFileResult
(* The first bytes of a file, at most count (fewer when the file is shorter): a signature sniff. *)
fun text_file_read_head{k:int}(path: string, count: int(k)):<1> TextFileResult

fun fs_open_read(path: string):<!wrt> int = "mac#anth_open_read"
fun fs_read(fd: int, buf: ptr, n: int):<!wrt> int = "mac#anth_read"
(* Writes, their bytes and metadata calls are counted (performance_ids.h, PERF_FILE_WRITES ...):
   an "ext#anth_counted_*" function is its counting wrapper in os/fs_buf.dats, the *_uncounted
   binding beside it the bare system call, called only by that wrapper. *)
fun fs_atomic_write(
    path: string,
    buf: ptr,
    n: Nat
):<!ntm,!ref,!wrt> int = "ext#anth_counted_atomic_write"
fun fs_atomic_write_uncounted(path: string, buf: ptr, n: int):<!wrt> int = "mac#anth_atomic_write"
fun fs_close(fd: int):<!wrt> void = "mac#anth_close"
(* The Linux file change notifications (inotify), the system calls as they are: the
   descriptor is read with fs_read, the records are decoded in ATS (src/ingress/watch.dats). *)
fun os_inotify_init(flags: int):<!wrt> int = "mac#inotify_init1"
fun os_inotify_add_watch(fd: int, path: string, mask: uint):<!wrt> int = "mac#inotify_add_watch"
fun os_inotify_rm_watch(fd: int, wd: int):<!wrt> int = "mac#inotify_rm_watch"
fun os_pause_microseconds(us: int):<!wrt> int = "mac#usleep"
fun fs_size(path: string):<!ntm,!ref,!wrt> int = "ext#anth_counted_size"
fun fs_size_uncounted(path: string):<!ref> int = "mac#anth_size"

typedef FileStamp = @{
    exists = bool,
    seconds = lint,
    nanoseconds = SubSecond,
    length = lint,
    device = ullint,
    inode = ullint
}

fun fs_stat_stamp_raw(
    path: string,
    seconds: &lint >> _,
    nanoseconds: &int >> _,
    length: &lint >> _,
    device: &ullint >> _,
    inode: &ullint >> _
):<!ntm,!ref,!wrt> int = "ext#anth_counted_stat_stamp"
fun fs_stat_stamp_uncounted(
    path: string,
    seconds: &lint >> _,
    nanoseconds: &int >> _,
    length: &lint >> _,
    device: &ullint >> _,
    inode: &ullint >> _
):<!wrt> int = "mac#anth_stat_stamp"
fun fs_file_stamp(path: string):<1> FileStamp
(* The creation time of path: 1 when the file system records one. *)
fun fs_birth_raw(
    path: string,
    seconds: &lint >> _,
    nanoseconds: &int >> _
):<!ntm,!ref,!wrt> int = "ext#anth_counted_stat_birth"
fun fs_birth_uncounted(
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
):<!ntm,!ref,!wrt> [r:int | ~1 <= r; r <= 1] int(r) = "ext#anth_counted_birth_attr_get"
fun fs_birth_attr_get_uncounted(
    path: string,
    seconds: &lint >> _,
    nanoseconds: &int >> _
):<!wrt> [r:int | ~1 <= r; r <= 1] int(r) = "mac#anth_birth_attr_get"
fun fs_birth_attr_set(
    path: string,
    seconds: lint,
    nanoseconds: int
):<!wrt> int = "mac#anth_birth_attr_set"
fun fs_isdir(path: string):<!ntm,!ref,!wrt> int = "ext#anth_counted_isdir"
fun fs_isdir_uncounted(path: string):<!ref> int = "mac#anth_isdir"
fun fs_exists(path: string):<!ntm,!ref,!wrt> int = "ext#anth_counted_exists"
fun fs_exists_uncounted(path: string):<!ref> int = "mac#anth_exists"
fun fs_mkdir(path: string):<!wrt> int = "mac#anth_mkdir"
fun fs_make_temp_dir(dst: ptr, capacity_bytes: int):<!wrt> int = "mac#anth_make_temp_dir"
fun fs_rename(a: string, b: string):<!wrt> int = "mac#rename"
(* Two directories (AT_FDCWD: the paths stand for themselves), two paths, and the flags. *)
fun os_renameat2(
    from: int,
    src: string,
    to: int,
    dst: string,
    flags: uint
):<!wrt> int = "mac#renameat2"
fun fs_unlink(path: string):<!wrt> int = "mac#unlink"
fun fs_rmdir(path: string):<!wrt> int = "mac#rmdir"
(* The first n bytes of what the symbolic link at path names, without following it: below 0 when
   path is no symbolic link. The system call as it is. *)
fun os_readlink(path: string, dst: ptr, n: size_t):<!wrt> ssize_t = "mac#readlink"
fun fs_copy_file(src: string, dst: string):<!ntm,!ref,!wrt> int = "ext#anth_counted_copy_file"
fun fs_copy_file_uncounted(src: string, dst: string):<!wrt> int = "mac#anth_copy_file"
fun fs_vfs_path(path: string, dst: ptr, dstmax: int):<!wrt> void = "mac#anth_vfs_path"
fun fs_vfs_name(path: string, dst: ptr, dstmax: int):<!wrt> void = "mac#anth_vfs_name"
fun fs_open_url(url: string):<!wrt> void = "mac#anth_open_url"
fun fs_instance_lock(path: string, owner_pid: &int >> _):<!wrt> int = "mac#anth_instance_lock"
fun fs_instance_unlock(fd: int):<!wrt> void = "mac#anth_instance_unlock"

(* An entry of an open directory by its name: the directory's descriptor (AT_FDCWD: the path stands for
   itself), the name and the flags. The system calls as they are. *)
fun os_openat(dir: int, name: string, flags: int):<!wrt> int = "mac#openat"
fun os_unlinkat(dir: int, name: string, flags: int):<!wrt> int = "mac#unlinkat"
(* The listing of an open directory's descriptor, which it then owns; the_null_ptr when there is none,
   and the descriptor is the caller's still. *)
fun os_fdopendir(fd: int):<!wrt> Ptr0 = "mac#fdopendir"
fun os_dirfd(d: ptr):<> int = "mac#dirfd"

fun dir_open(path: string, absent: &int >> _):<!ntm,!ref,!wrt> Ptr0 = "ext#anth_counted_opendir"
fun dir_open_uncounted(path: string, absent: &int >> _):<!wrt> Ptr0 = "mac#anth_opendir"
fun dir_close(d: ptr):<!wrt> void = "mac#anth_dirclose"
fun dir_next(d: ptr, name: ptr, namemax: int, isdir: &int >> _):<!wrt> int = "mac#anth_dirnext"

(* The monotonic clock in nanoseconds: CLOCK_MONOTONIC never reads below 0 and a C long is 64
   bits, so the count is a natural number at most I64_MAX (approved C boundary, 2026-12-19). *)
fun mono_ns():<!ref> [v:nat | v <= I64_MAX] llint(v) = "mac#anth_now_ns"
fun rss_kb():<!ref> int = "mac#anth_rss_kb"

fun c_fc_arabic_font(dst: ptr, n: int):<!wrt> int = "mac#anth_fc_arabic_font"
fun c_getenv(k: string):<!ref> string = "mac#anth_getenv"
(* The same variable as a value that tells a variable that is not set from an empty one. *)
fun c_getenv_opt(k: string):<!ref> Stropt0 = "mac#getenv"
fun c_fc_font(dst: ptr, n: int):<!wrt> int = "mac#anth_fc_font"
fun c_argc():<!ref> int = "mac#anth_argc"
fun c_argv(i: int):<!ref> string = "mac#anth_argv"
fun c_cwd(dst: ptr, n: int):<!wrt> int = "mac#anth_cwd"
