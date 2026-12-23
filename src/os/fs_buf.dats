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
staload "effect/need.sats"
staload "foundation/instant.sats"
#include "foundation/checked_ix.hats"

(* The gates of what the C calls of fs.sats answer: each int is read where it is answered
   (int_word) and one gate states what it may be. *)
implement int_range_rejected(site, v) =
    println!("event=int_range status=rejected op=", site, " value=", v)

(* A status word (0 or 1): a word outside 0 .. 1 is logged under the call's name and read as the near
   end, never silently. *)
fn external_flag{v:int}(
    site: string,
    word: int(v)
):<1> [r:nat | r <= 1; r == v || (v < 0 && r == 0) || (v > 1 && r == 1)] int(r) =
    if word < 0 then let
        val () = int_range_rejected{0,1}(site, word)
    in
        0
    end else if word <= 1 then
        word
    else let
        val () = int_range_rejected{0,1}(site, word)
    in
        1
    end

(* A size, a descriptor or a count: every negative word is the call's failure, ~1. *)
fn count_or_none{v:int}(v: int(v)):<> [r:int | (v >= 0 && r == v) || (v < 0 && r == ~1)] int(r) =
    if v >= 0 then v else ~1

(* The end of a system call that answers 0 when it took effect: why it did not is not known here
   (errno is not read), so a failure is IngressIoFailed. *)
fn zero_is_done{v:int}(status: int(v)):<> EffectEnd(v == 0) =
    if status = 0 then
        EffectDone()
    else
        EffectFailed(IngressIoFailed())

(* The same for a boundary function that answers 1 when it took effect. *)
fn one_is_done{r:nat | r <= 1}(status: int(r)):<> EffectEnd(r == 1) =
    if status = 1 then
        EffectDone()
    else
        EffectFailed(IngressIoFailed())

(* The kernel states the nanoseconds of a file time below one second; a word outside that is a broken
   producer: logged and read as the near end, as external_flag does. *)
fn sub_second{v:int}(v: int(v)):<1> SubSecond =
    if v < 0 then let
        val () = int_range_rejected{0,999999999}("file_time", v)
    in
        0
    end else if v < 1000000000 then
        v
    else let
        val () = int_range_rejected{0,999999999}("file_time", v)
    in
        999999999
    end

implement fs_open_file(path) = count_or_none(int_word(fs_open_read(path)))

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

implement fs_read_buf(fd, b, n) = let
    val bytes = read_count(int_word(fs_read(fd, bufn_ptr(b), n)), n)
    val () = performance_note(PERF_FILE_READS, 1)
    val () = performance_note(PERF_READ_BYTES, bytes)
in
    bytes
end

implement fs_write_buf(path, b, n) =
    external_flag("fs_write_buf", int_word(fs_atomic_write(path, buf_ptr(b), n)))

implement write_file(path, b) = one_is_done(fs_write_buf(path, b, buf_len(b)))

implement create_empty_file(path) =
    one_is_done(external_flag(
        "create_empty_file",
        int_word(fs_atomic_write(path, the_null_ptr, 0))
    ))

implement make_dir(path) = zero_is_done(int_word(fs_mkdir(path)))

implement rename_path(src, dst) = zero_is_done(int_word(fs_rename(src, dst)))

(* Linux ABI values (fcntl.h, linux/fs.h). *)
macdef AT_FDCWD = ~100
macdef RENAME_NOREPLACE = 1
macdef RENAME_EXCHANGE = 2

implement swap_paths(a, b) =
    zero_is_done(int_word(os_renameat2(AT_FDCWD, a, AT_FDCWD, b, i2u(RENAME_EXCHANGE))))

implement rename_new(src, dst) =
    zero_is_done(int_word(os_renameat2(AT_FDCWD, src, AT_FDCWD, dst, i2u(RENAME_NOREPLACE))))

implement unlink_file(path) = zero_is_done(int_word(fs_unlink(path)))

implement remove_dir(path) = zero_is_done(int_word(fs_rmdir(path)))

implement copy_file(src, dst) = zero_is_done(int_word(fs_copy_file(src, dst)))

implement make_temp_dir(dst) = let
    val made = count_or_none(int_word(fs_make_temp_dir(buf_ptr(dst), buf_cap(dst))))
in
    if made = 1 then
        EffectDone()
    else
        EffectFailed(IngressIoFailed())
end

implement path_exists(path) = fs_exists(path) = 1

implement path_is_dir(path) = fs_isdir(path) = 1

(* One byte of the target is enough: only whether there is a link to read is asked. *)
implement path_is_link(path) = let
    val room = bufn_make(1)
    val got = os_readlink(path, bufn_ptr(room), i2sz(1))
    val () = bufn_free(room)
in
    got >= g0int2int_int_ssize(0)
end

implement file_size(path) = count_or_none(int_word(fs_size(path)))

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

implement dir_open(path, absent) = let
    val () = note_metadata_call()
in
    dir_open_uncounted(path, absent)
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

implement birth_time(path, seconds, nanoseconds) = let
    var nanos: int = 0
in
    if fs_birth_raw(path, seconds, nanos) > 0 then let
        val () = nanoseconds := sub_second(int_word(nanos))
    in
        true
    end else
        false
end

implement kept_birth_time(path, seconds, nanoseconds) = let
    var nanos: int = 0
    val found = fs_birth_attr_get(path, seconds, nanos)
in
    if found > 0 then let
        val () = nanoseconds := sub_second(int_word(nanos))
    in
        BirthKept()
    end else if found = 0 then
        BirthNotKept()
    else
        BirthNoTimeRecord()
end

implement keep_birth_time(path, seconds, nanoseconds) =
    zero_is_done(int_word(fs_birth_attr_set(path, seconds, nanoseconds)))

implement open_dir(path, d) = let
    var absent: int = 0
    val () = d := dir_open(path, absent)
in
    if d > the_null_ptr then
        DirIsOpen()
    else if external_flag("open_dir", int_word(absent)) = 1 then
        DirIsAbsent()
    else
        DirNotOpened(IngressIoFailed())
end

(* Linux ABI values, x86-64 (fcntl.h): O_DIRECTORY, O_NOFOLLOW and O_CLOEXEC. *)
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
    val got = int_word(dir_next(d, bufn_ptr(name), n, isdir))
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

#define VFS_PATH_BYTES 512

implement vfs_path_of(path) = let
    val b = bufn_make(VFS_PATH_BYTES)
    val () = fs_vfs_path(path, bufn_ptr(b), VFS_PATH_BYTES - 1)
in
    buf_index_close(b)
end

implement vfs_name_of(path) = let
    val b = bufn_make(VFS_PATH_BYTES)
    val () = fs_vfs_name(path, bufn_ptr(b), VFS_PATH_BYTES - 1)
in
    buf_index_close(b)
end

(* IN_NONBLOCK and IN_CLOEXEC (sys/inotify.h). *)
macdef INOTIFY_NONBLOCK_CLOEXEC = 526336

implement inotify_open() = count_or_none(int_word(os_inotify_init(INOTIFY_NONBLOCK_CLOEXEC)))

implement inotify_watch(fd, path, mask) =
    count_or_none(int_word(os_inotify_add_watch(fd, path, mask)))

implement inotify_unwatch(fd, wd) = zero_is_done(int_word(os_inotify_rm_watch(fd, wd)))

implement inotify_read(fd, b, n) = let
    val got = count_or_none(int_word(fs_read(fd, bufn_ptr(b), n)))
in
    if got <= n then got else ~1
end

implement instance_lock(path, owner) = let
    var pid: int = 0
    val held = int_word(fs_instance_lock(path, pid))
    val named = count_or_none(int_word(pid))
    val () = if named > 0 then owner := named else owner := 0
in
    if held >= ~1 then held else ~2
end

implement pause_microseconds(us) = if os_pause_microseconds(us) < 0 then ~1 else 0

implement resident_kb() = count_or_none(int_word(rss_kb()))

implement argument_count() = let
    val n = count_or_none(int_word(c_argc()))
in
    if n >= 0 then n else 0
end

implement fs_file_stamp(path) = let
    var seconds: lint = 0L
    var nanos: int = 0
    var length: lint = 0L
    var device: ullint = 0ULL
    var inode: ullint = 0ULL
    val exists = fs_stat_stamp_raw(path, seconds, nanos, length, device, inode)
in
    @{
        exists = exists > 0,
        seconds = seconds,
        nanoseconds = sub_second(int_word(nanos)),
        length = length,
        device = device,
        inode = inode
    }
end

implement c_cwd_buf(dst, n) = external_flag("c_cwd_buf", int_word(c_cwd(bufn_ptr(dst), n))) = 1

implement c_fc_font_buf(dst, n) =
    external_flag("c_fc_font_buf", int_word(c_fc_font(bufn_ptr(dst), n))) = 1

implement c_fc_arabic_font_buf(dst, n) =
    external_flag("c_fc_arabic_font_buf", int_word(c_fc_arabic_font(bufn_ptr(dst), n))) = 1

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
    val count = (if size = 0 then 0 else fs_read_buf(fd, b, size)): [r:int | r >= ~1] int(r)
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
        val fd = fs_open_file(path)
    in
        if fd < 0 then
            TextFileError(IngressMissing())
        else
            read_owned(fd, size)
    end
end

implement text_file_read(path) = text_file_read_max(path, 2147483647)

implement text_file_read_head(path, count) = let
    val fd = fs_open_file(path)
in
    if fd < 0 then
        TextFileError(IngressMissing())
    else if count <= 0 then let
        val () = fs_close(fd)
    in
        TextFile(buf_make(1))
    end else let
        val b = bufn_make(with_terminator(count))
        val n = fs_read_buf(fd, b, count)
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
