(* os/files.sats over the calls of a POSIX system; those only Linux has are in
   os_linux/files_linux.dats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "airlock.sats"
staload "effect/need.sats"
staload "data_text/source/text_source.sats"
staload "core_runtime/performance.sats"
staload "os/answers.sats"
staload "os/files.sats"
staload "os_posix/descriptor.sats"
staload "os_posix/files_c.sats"
#include "foundation/checked_ix.hats"

(* One count per metadata call, nothing when the counters are off. *)
fn note_metadata_call():<!ntm,!ref,!wrt> void = performance_note(PERF_FS_METADATA, 1)

fn open_file(path: string):<!wrt> FdRead = count_or_none(int_word(fs_open_read(path)))

(* What read(2) answers: at most the n it was given, or ~1 when it failed. Any other word is no
   count of bytes in the buffer: logged, and read as a failed read. *)
fn read_count{n:nat}{v:int}(v: int(v), n: int(n)):<1> [r:int | ~1 <= r; r <= n] int(r) =
    if v < ~1 then let
        val () = int_range_rejected{~1,n}("fs_read_buf", v)
    in
        ~1
    end else if v <= n then
        v
    else let
        val () = int_range_rejected{~1,n}("fs_read_buf", v)
    in
        ~1
    end

(* The bytes read into b (0 at end of file), or ~1 when n is 0 or the read fails. *)
fn read_into{c,n:nat | n <= c}(
    fd: Fd,
    b: !BufN(c),
    n: int(n)
):<1> [r:int | ~1 <= r; r <= n] int(r) = let
    val bytes = read_count(int_word(fs_read(fd, bufn_ptr(b), n)), n)
    val () = performance_note(PERF_FILE_READS, 1)
    val () = performance_note(PERF_READ_BYTES, bytes)
in
    bytes
end

(* An atomic write is one write and one fsync of its temporary file, then a rename. *)
fn write_whole(path: string, bytes: ptr, n: Nat):<1> [r:nat | r <= 1] int(r) = let
    val () = performance_note(PERF_FILE_WRITES, 1)
    val () = performance_note(PERF_WRITE_BYTES, n)
in
    answered_flag("fs_write_buf", int_word(fs_atomic_write(path, bytes, n)))
end

implement fs_write_buf(path, b, n) = write_whole(path, buf_ptr(b), n)

implement write_file(path, b) = one_is_done(fs_write_buf(path, b, buf_len(b)))

implement create_empty_file(path) = one_is_done(write_whole(path, the_null_ptr, 0))

implement make_dir(path) = zero_is_done(int_word(fs_mkdir(path)))

implement rename_path(src, dst) = zero_is_done(int_word(fs_rename(src, dst)))

implement unlink_file(path) = zero_is_done(int_word(fs_unlink(path)))

implement remove_dir(path) = zero_is_done(int_word(fs_rmdir(path)))

(* A copy also ends with an fsync; its bytes are not known here. *)
implement copy_file(src, dst) = let
    val () = performance_note(PERF_FILE_WRITES, 1)
in
    zero_is_done(int_word(fs_copy_file(src, dst)))
end

implement make_temp_dir(dst) = let
    val made = count_or_none(int_word(fs_make_temp_dir(buf_ptr(dst), buf_cap(dst))))
in
    if made = 1 then
        EffectDone()
    else
        EffectFailed(IngressIoFailed())
end

(* What is at a path, symbolic links followed. *)
datatype FileFound(bool) =
    | FileThere(true) of ()
    | FileNone(false) of ()

fn stat_of(path: string, st: &FileStat? >> opt(FileStat, b)):<!wrt> #[b:bool] FileFound(b) =
    if os_stat(path, st) = 0 then
        FileThere()
    else
        FileNone()

implement path_exists(path) = let
    val () = note_metadata_call()
in
    int_word(os_access(path, F_OK)) = 0
end

fn names_directory(st: &FileStat):<> bool = g0uint_land(st.st_mode, S_IFMT) = S_IFDIR

fn is_directory(path: string):<!wrt> bool = let
    var st: FileStat?
in
    case+ stat_of(path, st) of
    | FileThere() => let
            prval () = opt_unsome(st)
            val dir = names_directory(st)
            prval () = topize(st)
        in
            dir
        end
    | FileNone() => let
            prval () = opt_unnone(st)
        in
            false
        end
end

implement path_is_dir(path) = let
    val () = note_metadata_call()
in
    is_directory(path)
end

(* One byte of the target is enough: only whether there is a link to read is asked. *)
implement path_is_link(path) = let
    val room = bufn_make(1)
    val got = os_readlink(path, bufn_ptr(room), i2sz(1))
    val () = bufn_free(room)
in
    got >= g0int2int_int_ssize(0)
end

(* The size as an int, or ~1 when it is none: a file above 2 GiB counts as not there. *)
fn size_in(st: &FileStat):<> [r:int | r >= ~1] int(r) = let
    val size = st.st_size
in
    if size < 0L then
        ~1
    else if size <= 2147483647L then
        count_or_none(int_word(g0int2int_lint_int(size)))
    else
        ~1
end

fn size_at(path: string):<!wrt> [r:int | r >= ~1] int(r) = let
    var st: FileStat?
in
    case+ stat_of(path, st) of
    | FileThere() => let
            prval () = opt_unsome(st)
            val size = size_in(st)
            prval () = topize(st)
        in
            size
        end
    | FileNone() => let
            prval () = opt_unnone(st)
        in
            ~1
        end
end

implement file_size(path) = let
    val () = note_metadata_call()
in
    size_at(path)
end

(* The nanoseconds of a file time; what no int holds is outside a second as well (sub_second). *)
fn nanoseconds_word(v: Wide):<> [r:int | r >= ~1] int(r) =
    if v < 0LL then
        ~1
    else if v <= 2147483647LL then
        int_of_llint(v)
    else
        2147483647

(* Nothing at the path: every field is 0. *)
fn no_stamp():<> PathStamp =
    @{exists = false, seconds = 0L, nanoseconds = 0, length = 0L, device = 0ULL, inode = 0ULL}

fn stamp_in(st: &FileStat):<1> PathStamp =
    @{
        exists = true,
        seconds = st.st_mtim.tv_sec,
        nanoseconds = sub_second(nanoseconds_word(st.st_mtim.tv_nsec)),
        length = st.st_size,
        device = st.st_dev,
        inode = st.st_ino
    }

implement path_stamp(path) = let
    var st: FileStat?
    val () = note_metadata_call()
in
    case+ stat_of(path, st) of
    | FileThere() => let
            prval () = opt_unsome(st)
            val stamp = stamp_in(st)
            prval () = topize(st)
        in
            stamp
        end
    | FileNone() => let
            prval () = opt_unnone(st)
        in
            no_stamp()
        end
end

implement open_dir(path, d) = let
    var absent: int = 0
    val () = note_metadata_call()
    val () = d := fs_opendir(path, absent)
in
    if d > the_null_ptr then
        DirIsOpen()
    else if answered_flag("open_dir", int_word(absent)) = 1 then
        DirIsAbsent()
    else
        DirNotOpened(IngressIoFailed())
end

implement dir_close(d) = fs_closedir(d)

(* Linux ABI values, x86-64 (fcntl.h): O_DIRECTORY, O_NOFOLLOW and O_CLOEXEC. *)
macdef AT_FDCWD = ~100
macdef OPEN_DIRECTORY = 65536
macdef OPEN_NO_FOLLOW = 131072
macdef OPEN_CLOSE_ON_EXEC = 524288
macdef AT_REMOVEDIR = 512

fn dir_descriptor(dir: ptr):<> [v:int] int(v) =
    if dir > the_null_ptr then
        int_word(os_dirfd(dir))
    else
        AT_FDCWD

(* The listing of what openat answered; a descriptor without one is closed. *)
fn dir_of_descriptor{v:int}(fd: int(v)):<!wrt> Ptr0 =
    if fd < 0 then
        the_null_ptr
    else let
        val d = os_fdopendir(fd)
    in
        if d > the_null_ptr then
            d
        else let
            val () = fs_close(fd)
        in
            the_null_ptr
        end
    end

implement open_dir_in(dir, name, d) = let
    val () = note_metadata_call()
    val flags = OPEN_DIRECTORY + OPEN_NO_FOLLOW + OPEN_CLOSE_ON_EXEC
    val () = d := dir_of_descriptor(int_word(os_openat(dir_descriptor(dir), name, flags)))
in
    if d > the_null_ptr then
        DirIsOpen()
    else
        DirNotOpened(IngressIoFailed())
end

implement unlink_in(dir, name) = zero_is_done(int_word(os_unlinkat(dir_descriptor(dir), name, 0)))

implement remove_dir_in(dir, name) =
    zero_is_done(int_word(os_unlinkat(dir_descriptor(dir), name, AT_REMOVEDIR)))

implement dir_next_entry(d, name, n) = let
    (* written by the listing whenever it reports an entry, the only case it is read *)
    var isdir: int = 0
    val got = int_word(fs_readdir(d, bufn_ptr(name), n, isdir))
in
    if got = 1 then (
        if isdir = 1 then
            DirNextSub()
        else if isdir = 0 then
            DirNextFile()
        else
            DirNextUnknown()
    ) else if got = 0 then
        DirNextEnd()
    else if got = ~1 then
        DirNextFailed(IngressIoFailed())
    else let
        (* no answer the listing gives: logged, and never read as the end *)
        val () = int_range_rejected{~1,1}("dir_next_buf", got)
    in
        DirNextFailed(IngressOutOfRange())
    end
end

implement working_directory(dst, n) =
    answered_flag("working_directory", int_word(fs_cwd(bufn_ptr(dst), n))) = 1

(* The buffer with its length set to n (n bytes of it are the contents). *)
fn with_length{c,k:nat | k <= c}(b: BufN(c), n: int(k)):<1> Buf = let
    var c: Buf = buf_index_close(b)
    val () = buf_extend(c, n)
in
    c
end

(* Room for n bytes and a C terminator. n = I32_MAX is past SZ_MAX, so bufn_make refuses that
   capacity whether or not the terminator is counted. *)
fn with_terminator{n:nat}(n: int(n)):<> [c:pos | c >= n] int(c) =
    if n < 2147483647 then n + 1 else n

(* The whole file in one owner of size + 1 bytes (room for a C terminator), its
   length the size. A short or failed read is an error: no caller sees half a file. *)
fn read_owned{s:nat}(fd: Fd, size: int(s)):<1> TextFileResult = let
    val b = bufn_make(with_terminator(size))
    val count = (if size = 0 then 0 else read_into(fd, b, size)): [r:int | r >= ~1] int(r)
    val () = fs_close(fd)
in
    (* size is not negative (the caller refused it), so a count equal to it is a natural *)
    if count = size then
        TextFile(with_length(b, count))
    else let
        val () = bufn_free(b)
    in
        TextFileError(IngressIoFailed())
    end
end

implement text_file_read_max(path, limit) = let
    val size = file_size(path)
in
    if size < 0 then
        TextFileError(IngressMissing())
    else if size > limit then
        TextFileError(IngressTooLarge())
    else let
        val fd = open_file(path)
    in
        if fd < 0 then
            TextFileError(IngressMissing())
        else
            read_owned(fd, size)
    end
end

implement text_file_read(path) = text_file_read_max(path, 2147483647)

implement text_file_read_head(path, count) = let
    val fd = open_file(path)
in
    if fd < 0 then
        TextFileError(IngressMissing())
    else if count <= 0 then let
        val () = fs_close(fd)
    in
        TextFile(buf_make(1))
    end else let
        val b = bufn_make(with_terminator(count))
        val n = read_into(fd, b, count)
        val () = fs_close(fd)
    in
        if n >= 0 then
            TextFile(with_length(b, n))
        else let
            val () = bufn_free(b)
        in
            TextFileError(IngressIoFailed())
        end
    end
end
