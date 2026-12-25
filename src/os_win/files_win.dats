(* os/files.sats over the calls of Windows: what is at a path, whole files read, and file times. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"

staload "mem.sats"
staload "effect/need.sats"
staload "data_text/source/text_source.sats"
staload "core_runtime/performance.sats"
staload "os/files.sats"
staload "os_win/handle.sats"
staload "os_win/wide.sats"
staload "os_win/files_c.sats"
staload "os_win/files_io.sats"
staload "os_win/files_path.sats"
staload "os_win/files_text.sats"
staload "os_win/files_time.sats"
#include "foundation/checked_ix.hats"

(* One count per metadata call, nothing when the counters are off. *)
fn note_metadata_call():<!ntm,!ref,!wrt> void = performance_note(PERF_FS_METADATA, 1)

(* ---- What is at a path -------------------------------------------------------------------- *)

fn found_followed(path: string):<1> Found = let
    val () = note_metadata_call()
in
    found_at(path, LinkFollowed())
end

(* A file the system refuses to tell of is there all the same. *)
implement path_exists(path) = let
    val found = found_followed(path)
in
    if found.exists then
        true
    else
        case+ found.fault of
        | FaultNothing() => false
        | FaultNoName() => false
        | FaultHeld() => true
        | FaultRefused() => true
        | FaultUnknown() => false
        | FaultOther() => false
end

implement path_is_dir(path) = let
    val found = found_followed(path)
in
    found.directory
end

implement path_is_link(path) = let
    val found = found_at(path, LinkItself())
in
    found.link
end

(* The size as an int, or ~1 when it is none: a file above 2 GiB counts as not there. *)
fn size_in(found: Found):<> [r:int | r >= ~1] int(r) = let
    val size = found.size
in
    if not(found.exists) then
        ~1
    else if size < 0LL then
        ~1
    else if size <= 2147483647LL then
        int_of_llint(size)
    else
        ~1
end

implement file_size(path) = size_in(found_followed(path))

implement path_stamp(path) = let
    val found = found_followed(path)
in
    if found.exists then
        @{
            exists = true,
            seconds = tick_seconds(found.written),
            nanoseconds = tick_part(found.written),
            length = found.size,
            device = found.device,
            inode = found.inode
        }
    else
        @{exists = false, seconds = 0LL, nanoseconds = 0, length = 0LL, device = 0ULL, inode = 0ULL}
end

(* ---- Whole files ---------------------------------------------------------------------------- *)

(* The bytes read into b (0 at end of file), or ~1 when the read fails. *)
fn read_into{h:addr}{c:nat}{n:pos | n <= c}(
    pf: !Held(h) | handle: ptr(h),
    b: !BufN(c),
    n: int(n)
):<1> [r:int | ~1 <= r; r <= n] int(r) = let
    val bytes = handle_read(pf | handle, b, n)
    val () = performance_note(PERF_FILE_READS, 1)
    val () = performance_note(PERF_READ_BYTES, bytes)
in
    bytes
end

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
fn read_owned{h:addr}{s:nat}(pf: Held(h) | handle: ptr(h), size: int(s)):<1> TextFileResult = let
    val b = bufn_make(with_terminator(size))
    val count = (
        if size = 0 then
            0
        else
            read_into(pf | handle, b, size)
    ): [r:int | r >= ~1] int(r)
    val () = handle_close(pf | handle)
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

fn open_to_read(path: string):<1> Opening =
    open_path(
        path,
        @{
            access = GENERIC_READ,
            share = share_all(),
            how = OPEN_EXISTING,
            flags = g0uint_lor(FILE_ATTRIBUTE_NORMAL, FILE_FLAG_SEQUENTIAL_SCAN)
        }
    )

implement text_file_read_max(path, limit) = let
    val size = file_size(path)
in
    if size < 0 then
        TextFileError(IngressMissing())
    else if size > limit then
        TextFileError(IngressTooLarge())
    else
        case+ open_to_read(path) of
        | ~Opened(held | handle) => read_owned(held | handle, size)
        | ~NotOpened(_) => TextFileError(IngressMissing())
end

implement text_file_read(path) = text_file_read_max(path, 2147483647)

(* At most count bytes of an open file; one read, so a file that has fewer gives what it has. *)
fn read_head{h:addr}{k:pos}(pf: Held(h) | handle: ptr(h), count: int(k)):<1> TextFileResult = let
    val b = bufn_make(with_terminator(count))
    val n = read_into(pf | handle, b, count)
    val () = handle_close(pf | handle)
in
    if n >= 0 then
        TextFile(with_length(b, n))
    else let
        val () = bufn_free(b)
    in
        TextFileError(IngressIoFailed())
    end
end

implement text_file_read_head(path, count) =
    case+ open_to_read(path) of
    | ~NotOpened(_) => TextFileError(IngressMissing())
    | ~Opened(held | handle) =>
        if count > 0 then
            read_head(held | handle, count)
        else let
            val () = handle_close(held | handle)
        in
            TextFile(buf_make(1))
        end

(* ---- Removal and folders ----------------------------------------------------------------------- *)

fn removed_at(path: string, kind: Removal):<1> Effected = let
    val way = @{
        access = g0uint_lor(ACCESS_DELETE, FILE_READ_ATTRIBUTES),
        share = share_all(),
        how = OPEN_EXISTING,
        flags = g0uint_lor(FILE_FLAG_BACKUP_SEMANTICS, FILE_FLAG_OPEN_REPARSE_POINT)
    }: OpenAs
in
    case+ open_path(path, way) of
    | ~Opened(held | handle) => handle_removed(held | handle, kind)
    | ~NotOpened(_) => EffectFailed(IngressIoFailed())
end

implement unlink_file(path) = removed_at(path, RemovalOfFile())

implement remove_dir(path) = removed_at(path, RemovalOfDirectory())

implement make_dir(path) =
    case+ wide_path(path) of
    | ~WideRefused() => EffectFailed(IngressIoFailed())
    | ~WideReady(w) => let
            val made = int_word(os_create_directory(wide_ptr(w), the_null_ptr))
            val () = wide_free(w)
        in
            if made <> 0 then
                EffectDone()
            else
                EffectFailed(IngressIoFailed())
        end

(* ---- File times ---------------------------------------------------------------------------------- *)

implement birth_time(path, seconds, nanoseconds) = let
    val found = found_followed(path)
in
    if found.created > 0LL then let
        val () = seconds := tick_seconds(found.created)
        val () = nanoseconds := tick_part(found.created)
    in
        true
    end else
        false
end

(* The creation time of a file can be set here, so the file system's own record is where it is kept and nothing
   stands beside it: birth_time tells what keep_birth_time set. *)
implement kept_birth_time(path, seconds, nanoseconds) = BirthNotKept()

fn created_set{t:nat | t <= I64_MAX}(path: string, ticks: llint(t)):<1> Effected = let
    val way = @{
        access = FILE_WRITE_ATTRIBUTES,
        share = share_all(),
        how = OPEN_EXISTING,
        flags = FILE_FLAG_BACKUP_SEMANTICS
    }: OpenAs
in
    case+ open_path(path, way) of
    | ~NotOpened(_) => EffectFailed(IngressIoFailed())
    | ~Opened(held | handle) => let
            var time: FileTime?
            val () = time.dwLowDateTime := low_word(ticks)
            val () = time.dwHighDateTime := high_word(ticks)
            val set = int_word(os_set_created(
                held, view@ time | handle,
                addr@ time,
                the_null_ptr,
                the_null_ptr
            ))
            val () = handle_close(held | handle)
        in
            if set <> 0 then
                EffectDone()
            else
                EffectFailed(IngressIoFailed())
        end
end

(* What a file system may round a time by, in ticks of 100 nanoseconds: FAT keeps two seconds. *)
macdef ROUNDED_TICKS = 20000000LL

(* Some places take a time and keep their own (Wine, some disks of the network): there it is not kept, and that is
   told. *)
fn is_created_at{t:nat | t <= I64_MAX}(path: string, ticks: llint(t)):<1> bool = let
    val now = (found_followed(path)).created
in
    if now <= 0LL then
        false
    else if now >= ticks then
        now - ticks <= ROUNDED_TICKS
    else
        ticks - now <= ROUNDED_TICKS
end

implement keep_birth_time(path, seconds, nanoseconds) = let
    val ticks = ticks_at(seconds, nanoseconds)
    val () = note_metadata_call()
in
    if ticks < 0LL then
        EffectFailed(IngressOutOfRange())
    else
        case+ created_set(path, ticks) of
        | ~EffectFailed(e) => EffectFailed(e)
        | ~EffectDone() =>
            if is_created_at(path, ticks) then
                EffectDone()
            else
                EffectFailed(IngressIoFailed())
end

(* ---- The working directory -------------------------------------------------------------------------- *)

macdef DIRECTORY_UNITS_MAX = 32768

(* What the call answered in units, u of them, into the n bytes of dst: whether it fits, its NUL with it. *)
fn directory_told{m,c,n:nat | n <= c; m <= SZ_MAX}(
    units: !BufN(m),
    u: uint,
    dst: !BufN(c),
    n: int(n)
):<1> bool = let
    val u = int_word(g0uint2int_uint_int(u))
    val whole = bufn_capacity(units) / 2
in
    if u <= 0 then
        false
    else if u >= whole then
        false
    else let
        var text: Buf = buf_make(1)
        val exact = text_of_wide(units, u, text)
        val () = path_from_system(text)
        val told = (if exact then text_into(text, dst, n) else false): bool
        val () = buf_free(text)
    in
        told
    end
end

implement working_directory(dst, n) = let
    val units = bufn_make(2 * DIRECTORY_UNITS_MAX)
    val u = os_current_directory(i2u(DIRECTORY_UNITS_MAX), bufn_ptr(units))
    val told = directory_told(units, u, dst, n)
    val () = bufn_free(units)
in
    told
end
