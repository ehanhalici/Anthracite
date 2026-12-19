#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "os/fs_buf.sats"
staload "os/fs.sats"
staload "core_runtime/performance.sats"
staload "airlock.sats"
staload "data_text/source/text_source.sats"
#include "foundation/checked_ix.hats"

(* A status word of a C call (0 or 1): the 32-bit int it is typed here, once; a word outside 0 .. 1
   is logged under the call's name and read as the near end, never silently. *)
fn external_flag(site: string, x: int):<1> [r:nat | r <= 1] int(r) = let
    val word = int_of_llint(llint_of_any_int(x))
in
    if word < 0 then let
        val () = int_range_rejected(site, x)
    in
        0
    end else if word <= 1 then
        word
    else let
        val () = int_range_rejected(site, x)
    in
        1
    end
end

implement fs_read_buf(fd, b, n) = let
    val bytes = checked_or_neg1("fs_read_buf", fs_read(fd, buf_ptr(b), n))
    val () = performance_note(PERF_FILE_READS, 1)
    val () = performance_note(PERF_READ_BYTES, bytes)
in
    bytes
end

implement fs_write_buf(path, b, n) =
    external_flag("fs_write_buf", fs_atomic_write(path, buf_ptr(b), n))

(* ---- Counted system calls (fs.sats): one count per call, nothing when counters are off. *)
fn note_metadata_call():<!ntm,!ref,!wrt> void = performance_note(PERF_FS_METADATA, 1)

(* An atomic write is one write and one fsync of its temporary file, then a rename. *)
implement fs_atomic_write(path, buf, n) = let
    val () = performance_note(PERF_FILE_WRITES, 1)
    val () = performance_note(PERF_WRITE_BYTES, n)
in
    fs_atomic_write_uncounted(path, buf, n)
end

(* A copy also ends with an fsync; its bytes are not known here. *)
implement fs_copy_file(src, dst) = let
    val () = performance_note(PERF_FILE_WRITES, 1)
in
    fs_copy_file_uncounted(src, dst)
end

implement fs_size(path) = let
    val () = note_metadata_call()
in
    fs_size_uncounted(path)
end

implement fs_isdir(path) = let
    val () = note_metadata_call()
in
    fs_isdir_uncounted(path)
end

implement fs_exists(path) = let
    val () = note_metadata_call()
in
    fs_exists_uncounted(path)
end

implement dir_open(path) = let
    val () = note_metadata_call()
in
    dir_open_uncounted(path)
end

implement fs_stat_stamp_raw(path, seconds, nanoseconds, length, device, inode) = let
    val () = note_metadata_call()
in
    fs_stat_stamp_uncounted(path, seconds, nanoseconds, length, device, inode)
end

implement fs_birth_raw(path, seconds, nanoseconds) = let
    val () = note_metadata_call()
in
    fs_birth_uncounted(path, seconds, nanoseconds)
end

implement fs_birth_attr_get(path, seconds, nanoseconds) = let
    val () = note_metadata_call()
in
    fs_birth_attr_get_uncounted(path, seconds, nanoseconds)
end

implement dir_next_buf(d, name, namemax, isdir) =
    external_flag("dir_next_buf", dir_next(d, buf_ptr(name), namemax, isdir))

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

implement c_cwd_buf(dst, n) = external_flag("c_cwd_buf", c_cwd(buf_ptr(dst), n))

implement c_fc_font_buf(dst, n) = external_flag("c_fc_font_buf", c_fc_font(buf_ptr(dst), n))

implement c_fc_arabic_font_buf(dst, n) =
    external_flag("c_fc_arabic_font_buf", c_fc_arabic_font(buf_ptr(dst), n))

(* The buffer with its length set to n (n bytes of it are the contents). *)
fn with_length{k:nat}(b: Buf, n: int(k)):<1> Buf = let
    var c: Buf = b
    val () = buf_extend(c, n)
in
    c
end

(* Room for n bytes and a C terminator. n = I32_MAX is past SZ_MAX, so buf_make refuses that
   capacity whether or not the terminator is counted. *)
fn with_terminator{n:nat}(n: int(n)):<> [c:int | c >= n] int(c) =
    if n < 2147483647 then n + 1 else n

(* The whole file in one owner of size + 1 bytes (room for a C terminator), its
   length the size. A short read is an error: no caller sees half a file. *)
fn read_owned{s:nat}(fd: int, size: int(s)):<1> TextFileResult = let
    val b = buf_make(with_terminator(size))
    val count = (if size = 0 then 0 else fs_read_buf(fd, b, size)): [r:int | r >= ~1] int(r)
    val () = fs_close(fd)
in
    (* size is not negative (the caller refused it), so a count equal to it is a natural *)
    if count >= 0 then (
        if count = size then
            TextFile(with_length(b, count))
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

(* The size the OS reports enters typed code here, once (any int is a 32-bit int). *)
implement text_file_read_max(path, limit) = let
    val size = int_of_llint(llint_of_any_int(fs_size(path)))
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
        val b = buf_make(with_terminator(count))
        val n = fs_read_buf(fd, b, count)
        val () = fs_close(fd)
    in
        if n >= 0 then
            TextFile(with_length(b, n))
        else let
            val () = buf_free(b)
        in
            TextFileError(n)
        end
    end
end
