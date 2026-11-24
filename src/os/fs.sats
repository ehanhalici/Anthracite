%{#
#include "os/fs.cats"
%}
staload "mem.sats"
staload "data_text/source/text_source.sats"

(* The one whole-file reader of the program (stat, open, one read, close).
   src/ingress wraps it with the Ingress capability; a caller without the
   capability that still reads (listed in tools/lint/ingress.toml) uses it
   directly. TextFileError carries ~1 when the file is missing or its size is
   unknown, ~2 when it is larger than limit, else the short read count. *)
fun text_file_read(path: string): TextFileResult
fun text_file_read_max(path: string, limit: int): TextFileResult
(* The first bytes of a file, at most count (fewer when the file is shorter): a signature sniff. *)
fun text_file_read_head(path: string, count: int): TextFileResult

fun fs_open_read(path: string): int = "mac#anth_open_read"
fun fs_read(fd: int, buf: ptr, n: int): int = "mac#anth_read"
fun fs_atomic_write(path: string, buf: ptr, n: int): int = "mac#anth_atomic_write"
fun fs_close(fd: int): void = "mac#anth_close"
fun os_pause_microseconds(us: int): int = "mac#usleep"
fun fs_size(path: string): int = "mac#anth_size"
fun fs_mtime(path: string): int = "mac#anth_mtime"
fun fs_size_mtime(path: string, mtime: &int >> _): int = "mac#anth_size_mtime"
typedef FileStamp = @{exists=bool,seconds=lint,nanoseconds=int,length=lint,device=ullint,inode=ullint}
fun fs_stat_stamp_raw(path: string,seconds: &lint >> _,nanoseconds: &int >> _,length: &lint >> _,
  device: &ullint >> _,inode: &ullint >> _): int = "mac#anth_stat_stamp"
fun fs_file_stamp(path: string): FileStamp
fun fs_file_stamp_equal(a: FileStamp,b: FileStamp): bool
fun fs_isdir(path: string): int = "mac#anth_isdir"
fun fs_exists(path: string): int = "mac#anth_exists"
fun fs_mkdir(path: string): int = "mac#anth_mkdir"
fun fs_make_temp_dir(dst: ptr, capacity_bytes: int): int = "mac#anth_make_temp_dir"
fun fs_rename(a: string, b: string): int = "mac#rename"
fun fs_unlink(path: string): int = "mac#unlink"
fun fs_rmdir(path: string): int = "mac#rmdir"
fun fs_remove_tree(path: string): void = "mac#anth_remove_tree"
fun fs_copy_file(src: string, dst: string): int = "mac#anth_copy_file"
fun fs_vfs_path(path: string, dst: ptr, dstmax: int): void = "mac#anth_vfs_path"
fun fs_open_url(url: string): void = "mac#anth_open_url"
fun fs_instance_lock(path: string, owner_pid: &int >> _): int = "mac#anth_instance_lock"
fun fs_instance_unlock(fd: int): void = "mac#anth_instance_unlock"

fun dir_open(path: string): ptr = "mac#opendir"
fun dir_close(d: ptr): void = "mac#anth_dirclose"
fun dir_next(d: ptr, name: ptr, namemax: int, isdir: &int >> _): int = "mac#anth_dirnext"

fun mono_ns(): lint = "mac#anth_now_ns"
fun rss_kb(): int = "mac#anth_rss_kb"

fun c_strlen(s: string): int = "mac#strlen"
fun c_strcmp(a: string, b: string): int = "mac#strcmp"
fun c_fc_arabic_font(dst: ptr, n: int): int = "mac#anth_fc_arabic_font"
fun c_str_byte(s: string, i: int): int = "mac#anth_str_byte"
fun c_str_ptr(s: string): ptr = "mac#anth_str_ptr"
fun c_getenv(k: string): string = "mac#anth_getenv"
fun c_fc_font(dst: ptr, n: int): int = "mac#anth_fc_font"
fun c_argc(): int = "mac#anth_argc"
fun c_argv(i: int): string = "mac#anth_argv"
fun c_cwd(dst: ptr, n: int): int = "mac#anth_cwd"

fun n_i2d(i: int): double = "mac#anth_i2d"
fun n_d2i(d: double): int = "mac#anth_d2i"
fun n_cos(x: double): double = "mac#cos"
fun n_floor(x: double): double = "mac#floor"
