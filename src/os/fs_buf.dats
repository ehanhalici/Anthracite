#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "mem.sats"
staload "os/fs_buf.sats"
staload "os/fs.sats"
staload "core_runtime/performance.sats"
staload "airlock.sats"
staload "data_text/source/text_source.sats"
#include "foundation/checked_ix.hats"

implement fs_read_buf(fd, b, n) = let
    val bytes = checked_or_neg1("fs_read_buf", fs_read(fd, buf_ptr(b), n))
    val () = performance_note(PERF_READ_BYTES, bytes)
in
    bytes
end

implement fs_write_buf(path, b, n) =
    checked_flag("fs_write_buf", fs_atomic_write(path, buf_ptr(b), n))

implement dir_next_buf(d, name, namemax, isdir) =
    checked_flag("dir_next_buf", dir_next(d, buf_ptr(name), namemax, isdir))

implement fs_vfs_buf(path, dst, dstmax) = fs_vfs_path(path, buf_ptr(dst), dstmax)

implement fs_file_stamp(path) = let
    var seconds: lint = 0L
    var nanoseconds: int = 0
    var length: lint = 0L
    var device: ullint = 0ULL
    var inode: ullint = 0ULL
    val exists = fs_stat_stamp_raw(path, seconds, nanoseconds, length, device, inode)
in
    @{
        exists = exists > 0,
        seconds = seconds,
        nanoseconds = nanoseconds,
        length = length,
        device = device,
        inode = inode
    }
end

implement fs_file_stamp_equal(a, b) =
    a.exists = b.exists
        andalso a.seconds = b.seconds
        andalso a.nanoseconds = b.nanoseconds
        andalso a.length = b.length
        andalso a.device = b.device
        andalso a.inode = b.inode

implement c_cwd_buf(dst, n) = checked_flag("c_cwd_buf", c_cwd(buf_ptr(dst), n))

implement c_fc_font_buf(dst, n) = checked_flag("c_fc_font_buf", c_fc_font(buf_ptr(dst), n))

implement c_fc_arabic_font_buf(dst, n) =
    checked_flag("c_fc_arabic_font_buf", c_fc_arabic_font(buf_ptr(dst), n))

(* The whole file in one owner of size + 1 bytes (room for a C terminator), its
   length the size. A short read is an error: no caller sees half a file. *)
fun read_owned(fd: int, size: int): TextFileResult = let
    val b = buf_make(size + 1)
    val count = (if size = 0 then 0 else fs_read_buf(fd, b, size)): int
    val () = fs_close(fd)
in
    if count = size then (
        if buf_set_len_checked(b, size) then
            TextFile(b)
        else let
            val () = buf_free(b)
        in
            TextFileError(count)
        end
    ) else let
        val () = buf_free(b)
    in
        TextFileError(count)
    end
end

implement text_file_read_max(path, limit) = let
    val size = fs_size(path)
in
    if size < 0 then
        TextFileError(~1)
    else if size > limit then
        TextFileError(~2)
    else let
        val fd = fs_open_read(path)
    in
        if fd < 0 then
            TextFileError(~1)
        else
            read_owned(fd, size)
    end
end

implement text_file_read(path) = text_file_read_max(path, 2147483647)

implement text_file_read_head(path, count) = let
    val fd = fs_open_read(path)
in
    if fd < 0 then
        TextFileError(~1)
    else if count <= 0 then let
        val () = fs_close(fd)
    in
        TextFile(buf_make(1))
    end else let
        val b = buf_make(count + 1)
        val n = fs_read_buf(fd, b, count)
        val () = fs_close(fd)
    in
        if n >= 0 then (
            if buf_set_len_checked(b, n) then
                TextFile(b)
            else let
                val () = buf_free(b)
            in
                TextFileError(n)
            end
        ) else let
            val () = buf_free(b)
        in
            TextFileError(n)
        end
    end
end
