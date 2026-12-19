staload "mem.sats"

(* Buf-based file-system and font-path entry points over the raw os/fs calls. *)
(* The bytes read (0 at end of file), or ~1 when fd, buffer or n is unusable or read fails. *)
fun fs_read_buf(fd: int, b: !Buf, n: int):<1> [r:int | r >= ~1] int(r)
(* 1 when the n bytes reached path atomically, else 0. *)
fun fs_write_buf(path: string, b: !Buf, n: int):<1> [r:nat | r <= 1] int(r)
(* 1 when an entry was written to name, 0 at the end of the directory. *)
fun dir_next_buf(d: ptr, name: !Buf, namemax: int, isdir: &int >> _):<1> [r:nat | r <= 1] int(r)
fun fs_vfs_buf(path: string, dst: !Buf, dstmax: int):<!wrt> void
(* 1 when dst holds the path, else 0. *)
fun c_cwd_buf(dst: !Buf, n: int):<1> [r:nat | r <= 1] int(r)
(* 1 when dst holds a font file path, else 0. *)
fun c_fc_font_buf(dst: !Buf, n: int):<1> [r:nat | r <= 1] int(r)
fun c_fc_arabic_font_buf(dst: !Buf, n: int):<1> [r:nat | r <= 1] int(r)
