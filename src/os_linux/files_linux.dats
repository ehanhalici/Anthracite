(* The functions of os/files.sats a POSIX system has no call for. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "airlock.sats"
staload "effect/need.sats"
staload "core_runtime/performance.sats"
staload "os/answers.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os_linux/files_c.sats"
staload "os_linux/files_place.sats"
#include "foundation/checked_ix.hats"

(* ---- Renames ------------------------------------------------------------------------ *)

(* The word of a call made by number, which answers a C long: 0, or ~1 when it failed. *)
fn call_word(answer: lint):<> [r:int] int(r) = int_word(g0int2int_lint_int(answer))

(* How a rename with flags ended. RenameUnknown: the system, the kernel or the file system has no such call. *)
datatype RenameEnd =
    | RenameDone
    | RenameUnknown
    | RenameRefused

(* Why the rename just made failed. *)
fn rename_fault():<!ref> RenameEnd = let
    val fault = int_word(errno_now)
in
    if fault = EINVAL then
        RenameUnknown()
    else if fault = ENOSYS then
        RenameUnknown()
    else
        RenameRefused()
end

fn rename_as(src: string, dst: string, flags: uint):<1> RenameEnd =
    if not(has_numbered_calls()) then
        RenameUnknown()
    else if call_word(os_renameat2(SYS_renameat2, AT_FDCWD, src, AT_FDCWD, dst, flags)) = 0 then
        RenameDone()
    else
        rename_fault()

implement swap_paths(a, b) =
    case+ rename_as(a, b, RENAME_EXCHANGE) of
    | RenameDone() => EffectDone()
    | RenameUnknown() => EffectFailed(IngressIoFailed())
    | RenameRefused() => EffectFailed(IngressIoFailed())

(* The free name taken by a second name for the same file, whose first one then goes. One that stays does so
   beside the file it is, so the new name has it either way. A directory has no second name. *)
fn linked_new(src: string, dst: string):<1> Effected =
    if int_word(os_link(src, dst)) = 0 then let
        val () = effect_free(unlink_file(src))
    in
        EffectDone()
    end else
        EffectFailed(IngressIoFailed())

implement rename_new(src, dst) =
    case+ rename_as(src, dst, RENAME_NOREPLACE) of
    | RenameDone() => EffectDone()
    | RenameUnknown() => linked_new(src, dst)
    | RenameRefused() => EffectFailed(IngressIoFailed())

(* ---- File times ---------------------------------------------------------------------- *)

(* One count per metadata call, nothing when the counters are off. *)
fn note_metadata_call():<!ntm,!ref,!wrt> void = performance_note(PERF_FS_METADATA, 1)

(* What statx tells of the file at a path. *)
datatype StatxFound(bool) =
    | StatxThere(true) of ()
    | StatxNone(false) of ()

fn statx_of(path: string, st: &StatxAnswer? >> opt(StatxAnswer, b)):<1> #[b:bool] StatxFound(b) =
    if not(has_numbered_calls()) then let
        prval () = opt_none(st)
    in
        StatxNone()
    end else if os_statx(SYS_statx, AT_FDCWD, path, 0, STATX_BTIME, st) = 0L then
        StatxThere()
    else
        StatxNone()

(* The creation time in the answer: false, and nothing written, when the file system keeps none. *)
fn birth_in(st: &StatxAnswer, seconds: &llint >> _, nanoseconds: &SubSecond >> _):<1> bool =
    if g0uint_land(st.stx_mask, STATX_BTIME) = 0U then
        false
    else let
        val () = seconds := st.stx_btime.tv_sec
        val () = nanoseconds := sub_second(int_word(g0uint2int_uint_int(st.stx_btime.tv_nsec)))
    in
        true
    end

implement birth_time(path, seconds, nanoseconds) = let
    var st: StatxAnswer?
    val () = note_metadata_call()
in
    case+ statx_of(path, st) of
    | StatxThere() => let
            prval () = opt_unsome(st)
            val known = birth_in(st, seconds, nanoseconds)
            prval () = topize(st)
        in
            known
        end
    | StatxNone() => let
            prval () = opt_unnone(st)
        in
            false
        end
end

(* The extended attribute that keeps a file's creation time across a save that replaces it. *)
macdef BIRTH_ATTRIBUTE = "user.anthracite.created"

(* What the read of the attribute gave: a record of the size it is kept in, one of another size, or none
   (no attribute, no file, or a file system without attributes). *)
datatype RecordRead =
    | RecordWhole
    | RecordOtherSize
    | RecordNone

(* got is what the call just made answered: errno is its own still. *)
fn record_read{g:int}(got: int(g)):<!ref> RecordRead =
    if got < 0 then (
        if errno_now = ERANGE then
            RecordOtherSize()
        else
            RecordNone()
    ) else if i2sz(got) = sizeof<BirthRecord> then
        RecordWhole()
    else
        RecordOtherSize()

(* A record whose nanoseconds are no part of a second is no time. *)
fn time_in(
    record: &BirthRecord,
    seconds: &llint >> _,
    nanoseconds: &SubSecond >> _
):<1> BirthKeeping = let
    val part = record.nanoseconds
in
    if part < 0LL then
        BirthNoTimeRecord()
    else if part > 999999999LL then
        BirthNoTimeRecord()
    else let
        val () = seconds := record.seconds
        val () = nanoseconds := sub_second(int_of_llint(part))
    in
        BirthKept()
    end
end

implement kept_birth_time(path, seconds, nanoseconds) = let
    var record: BirthRecord = @{seconds = 0LL, nanoseconds = 0LL}
    val () = note_metadata_call()
    val got = os_getxattr(path, BIRTH_ATTRIBUTE, record, sizeof<BirthRecord>)
in
    case+ record_read(int_word(g0int2int_ssize_int(got))) of
    | RecordWhole() => time_in(record, seconds, nanoseconds)
    | RecordOtherSize() => BirthNoTimeRecord()
    | RecordNone() => BirthNotKept()
end

implement keep_birth_time(path, seconds, nanoseconds) = let
    var record: BirthRecord = @{seconds = seconds, nanoseconds = llint_of_any_int(nanoseconds)}
in
    zero_is_done(int_word(os_setxattr(path, BIRTH_ATTRIBUTE, record, sizeof<BirthRecord>, 0)))
end

(* ---- The unsaved copies --------------------------------------------------------------- *)

(* The unsaved copy of the note at a path is the file "<folder>/<hash>_<name>": the hash of the whole path
   in eight hexadecimal digits (32-bit FNV-1a, whose arithmetic is modulo 2^32), then what follows the
   last '/' of the path, at most COPY_NAME_BYTES of it and whole characters. The names are those of the copies
   already on the disk: a change here would lose them. *)
(* The path of a copy has at most COPY_PATH_MAX bytes, in a room that also holds its NUL: more than the folder, the
   hash and the longest name take. *)
stadef COPY_PATH_MAX = 510

(* As long as a file's name can be (255 bytes) with the hash and the '_' before it and ".base" behind it. *)
macdef COPY_NAME_BYTES = 241

#define COPY_PATH_MAX 510
#define COPY_ROOM_BYTES 512

vtypedef CopyRoom = BufN(512)
typedef CopyEnd = [e:nat | e <= COPY_PATH_MAX] int(e)

macdef FNV_START = 2166136261U
macdef FNV_PRIME = 16777619U

fun path_hash{n,i:nat | i <= n} .<n-i>. (path: string(n), i: size_t(i), h: uint):<> uint =
    if string_is_atend(path, i) then
        h
    else let
        val byte = char2u2uint0(string_get_at(path, i))
    in
        path_hash(path, succ(i), g0uint_mul(g0uint_lxor(h, byte), FNV_PRIME))
    end

(* Where the name in the path starts: past the last '/' from i on, or at start when there is none. *)
fun name_start{n,i,s:nat | s <= i; i <= n} .<n-i>. (
    path: string(n),
    i: size_t(i),
    start: size_t(s)
):<> [r:nat | r <= n] size_t(r) =
    if string_is_atend(path, i) then
        start
    else if string_get_at(path, i) = '/' then
        name_start(path, succ(i), succ(i))
    else
        name_start(path, succ(i), start)

(* Each of the three below writes from at on and answers where the next byte goes. *)
fn put_byte(b: !CopyRoom, at: CopyEnd, v: ByteValue):<!wrt> CopyEnd =
    if at < COPY_PATH_MAX then let
        val () = bufn_set(b, at, v)
    in
        at + 1
    end else
        at

fun put_text{n,i:nat | i <= n} .<n-i>. (
    b: !CopyRoom,
    at: CopyEnd,
    text: string(n),
    i: size_t(i)
):<!wrt> CopyEnd =
    if string_is_atend(text, i) then
        at
    else let
        val v = byte_nat(byte_of_uint(char2u2uint0(string_get_at(text, i))))
    in
        put_text(b, put_byte(b, at, v), text, succ(i))
    end

(* The bytes of text from i to e. *)
fun put_part{n,i,e:nat | i <= e; e <= n} .<e-i>. (
    b: !CopyRoom,
    at: CopyEnd,
    text: string(n),
    i: size_t(i),
    e: size_t(e)
):<!wrt> CopyEnd =
    if i < e then let
        val v = byte_nat(byte_of_uint(char2u2uint0(string_get_at(text, i))))
    in
        put_part(b, put_byte(b, at, v), text, succ(i), e)
    end else
        at

(* The place e, moved back to s at most, where no character of UTF-8 is cut: a byte that goes on with one has
   the bits 10 first. *)
fun character_before{n,s,e:nat | s <= e; e < n} .<e>. (
    text: string(n),
    s: size_t(s),
    e: size_t(e)
):<> [r:nat | s <= r; r <= e] size_t(r) =
    if e <= s then
        e
    else if (char2u2uint0(string_get_at(text, e)) land 0xC0u) = 0x80u then
        character_before(text, s, pred(e))
    else
        e

(* The name in the path from start on, cut where it is too long. *)
fn put_name{n,s:nat | s <= n}(
    b: !CopyRoom,
    at: CopyEnd,
    path: string(n),
    start: size_t(s)
):<!wrt> CopyEnd = let
    val size = string_length(path)
in
    if size - start > i2sz(COPY_NAME_BYTES) then
        put_part(b, at, path, start, character_before(path, start, start + i2sz(COPY_NAME_BYTES)))
    else
        put_part(b, at, path, start, size)
end

fn hex_digit(d: natLt(16)):<> ByteValue = if d < 10 then 48 + d else 87 + d

(* The last left hexadecimal digits of h, the highest first. *)
fun put_hex{k:nat | k <= 8} .<k>. (
    b: !CopyRoom,
    at: CopyEnd,
    h: uint,
    left: int(k)
):<!wrt> CopyEnd =
    if left = 0 then
        at
    else let
        val low = byte_nat(byte_of_uint(g0uint_lsr_uint(h, 4 * (left - 1))))
    in
        put_hex(b, put_byte(b, at, hex_digit(low % 16)), h, left - 1)
    end

implement vfs_name_of(path) = let
    val b = bufn_make(COPY_ROOM_BYTES)
    val path = airlock_string(path)
    val () =
        if string_is_atend(path, i2sz(0)) then
            ()
        else let
            val at = put_text(b, 0, airlock_string(copies_folder()), i2sz(0))
            val at = put_byte(b, at, 47)
            val at = put_hex(b, at, path_hash(path, i2sz(0), FNV_START), 8)
            val at = put_byte(b, at, 95)
            val at = put_name(b, at, path, name_start(path, i2sz(0), i2sz(0)))
        in
            bufn_set(b, at, 0)
        end
in
    buf_index_close(b)
end

implement vfs_path_of(path) = let
    val () =
        if cstr_is_empty(path) then
            ()
        else
            (* a folder already there is the usual failure, and any other shows when the copy is written *)
            effect_free(make_dir(copies_folder()))
in
    vfs_name_of(path)
end
