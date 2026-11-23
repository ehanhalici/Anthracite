staload "mem.sats"

(* Buf-based file-system and font-path entry points over the raw os/fs calls. *)
fun fs_read_buf(fd: int, b: !Buf, n: int): int
fun fs_write_buf(path: string, b: !Buf, n: int): int
fun dir_next_buf(d: ptr, name: !Buf, namemax: int, isdir: &int >> _): int
fun fs_vfs_buf(path: string, dst: !Buf, dstmax: int): void
fun c_cwd_buf(dst: !Buf, n: int): int
fun c_fc_font_buf(dst: !Buf, n: int): int
fun c_fc_arabic_font_buf(dst: !Buf, n: int): int
