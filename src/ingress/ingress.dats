#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "os/fs_buf.sats"
staload "data_text/source/text_source.sats"
staload "data_ast/document/doc.sats"
staload "foundation/instant.sats"
#include "foundation/doc_pixel_ops.hats"
#include "foundation/quotient.hats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
#include "ingress/ingress_door.hats"

(* skill.md 1. kural istisnasi: ATS2 soyut tip gerceklemesi (sats'taki absview). Kanit disi cast veya ham C yoktur:
   yetki yalnizca bir tip duzeyi isarettir, calisma zamaninda hicbir sey tasimaz. *)
assume Ingress = unit_v
assume WorkerIngress = unit_v

implement ingress_open() = (unit_v() | ())

primplement ingress_close(pf) = let
    prval unit_v() = pf
in
    ()
end

implement ingress_worker_open() = (unit_v() | ())

primplement ingress_worker_close(w) = let
    prval unit_v() = w
in
    ()
end

(* ---- Files ---------------------------------------------------------------- *)

(* The one reader (os/fs_buf.dats text_file_read_max) under the capability: absent is not a
   failure; a file above limit is TooLarge; anything else that fails is IoFailed. *)
fun read_checked{l:int}(path: string, limit: int(l)): FileRead =
    case+ text_file_read_max(path, limit) of
    | ~TextFile(b) => FileBytes(b)
    | ~TextFileError(e) =>
        if ine(fs_exists(path), 1) then
            FileMissing()
        else
            FileRejected(
                case+ e of
                | IngressTooLarge() => IngressTooLarge()
                | IngressMissing() => IngressIoFailed()
                | IngressIoFailed() => IngressIoFailed()
                | IngressBadUtf8() => IngressIoFailed()
                | IngressOutOfRange() => IngressIoFailed()
                | IngressMalformed() => IngressIoFailed()
            )

implement ingress_read_file(pf | path, limit) = read_checked(path, limit)

(* The note's unsaved copy under /dev/shm/anthracite (os fs_vfs_path) is read in its
   place when it exists and is not empty, as doc_load does. *)
fun note_source(path: string, vfs: !Buf): string = let
    val () = fs_vfs_buf(path, vfs, 511)
    val vp = buf_cstr(vfs)
in
    if not(cstr_is_empty(vp)) andalso ieq(fs_exists(vp), 1) andalso igt(fs_size(vp), 0) then
        vp
    else
        path
end

fun read_note_at(path: string): NoteRead =
    case+ read_checked(path, INGRESS_NOTE_MAX_BYTES) of
    | ~FileMissing() => NoteMissing()
    | ~FileRejected(e) => NoteRejected(e)
    | ~FileBytes(b) =>
        case+ doc_note_admit(b) of
        | ~NoteAdmitted(note) => NoteRead(note)
        | ~NoteInvalidUtf8() => NoteRejected(IngressBadUtf8())

implement ingress_read_note(pf | path) = let
    val vfs = buf_make(512)
    val r = read_note_at(note_source(path, vfs))
    val () = buf_free(vfs)
in
    r
end

implement ingress_stat(pf | path) = let
    val size = fs_size(path)
in
    if ieq(fs_isdir(path), 1) then
        Stat(KindDir(), 0)
    else if ine(fs_exists(path), 1) then
        StatMissing()
    else let
        val n = ingress_int(size)
    in
        if n >= 0 then
            Stat(KindFile(), n)
        else
            StatRejected(IngressOutOfRange())
    end
end

implement ingress_is_dir(pf | path) = ieq(fs_isdir(path), 1)

implement ingress_exists(pf | path) = ieq(fs_exists(path), 1)

implement ingress_dir_open(pf | path) = let
    val d = dir_open(path)
in
    if d = 0 then
        None_vt()
    else let
        var parent = buf_make(64)
        val () = buf_push_cstr(parent, path)
    in
        Some_vt(IngressDirOf(d, parent))
    end
end

(* An entry whose kind the directory does not report is asked of the file system by its full path. *)
fun entry_kind(parent: !Buf, name: !Buf, isdir: int): DirEntry =
    if ieq(isdir, 1) then
        DirSub()
    else if ieq(isdir, 0) then
        DirFile()
    else let
        val full = child_of_name(parent, name)
        val sub = ieq(fs_isdir(buf_cstr(full)), 1)
        val () = buf_free(full)
    in
        if sub then DirSub() else DirFile()
    end

implement ingress_dir_next(pf | d, name) = let
    val+ @IngressDirOf(handle, parent) = d
    (* written by the listing whenever it reports an entry, the only case it is read *)
    var isdir: int = 0
    val () = buf_ensure(name, INGRESS_NAME_MAX + 1)
    val got = dir_next_buf(handle, name, INGRESS_NAME_MAX, isdir)
    val () = buf_trim_nul(name)
    val r = (
        if got = 1 then
            entry_kind(parent, name, isdir)
        else
            DirEnd()
    ): DirEntry
    prval () = fold@(d)
in
    r
end

implement ingress_dir_close(pf | d) = let
    val+ ~IngressDirOf(handle, parent) = d
    val () = dir_close(handle)
in
    buf_free(parent)
end

(* ---- Configuration -------------------------------------------------------- *)

fun ensure_dir_at(path: string): bool =
    if ieq(fs_exists(path), 1) then
        true
    else if ieq(fs_mkdir(path), 0) then
        true
    else
        ieq(fs_exists(path), 1)

implement ingress_ensure_dir(pf | path) = ensure_dir_at(path)

fun push_str(b: &Buf >> Buf, s: string): void = let
    val () = buf_push_cstr(b, s)
in
    buf_terminate(b)
end

(* <home>/.config, then <home>/.config/anthracite (home "" is the working directory). *)
fun home_config_dir(b: &Buf >> Buf, home: string): bool = let
    val () =
        if not(cstr_is_empty(home)) then
            (push_str(b, home); push_str(b, "/.config"))
        else
            push_str(b, ".config")
    val made_config = ensure_dir_at(buf_cstr(b))
    val () = push_str(b, "/anthracite")
    val made_app = ensure_dir_at(buf_cstr(b))
in
    made_config andalso made_app
end

implement ingress_write_file(pf | path, b, n) = ieq(fs_write_buf(path, b, n), 1)

implement ingress_rename(pf | src, dst) = ieq(fs_rename(src, dst), 0)

implement ingress_unlink(pf | path) = ieq(fs_unlink(path), 0)

implement ingress_mkdir(pf | path) = ieq(fs_mkdir(path), 0)

implement ingress_rmdir(pf | path) = ieq(fs_rmdir(path), 0)

(* ---- Process ---------------------------------------------------------------- *)

implement ingress_args_of(count, first, second) =
    if count > 2 andalso c_strcmp(first, "--fold-dump") = 0 then
        RunFoldDump(second)
    else if count > 1 andalso c_strcmp(first, "--selftest") = 0 then
        RunSelfTest()
    else if count > 1 then
        RunNormal(Some_vt(first))
    else
        RunNormal(None_vt())

implement ingress_args(pf | ) = ingress_args_of(c_argc(), c_argv(1), c_argv(2))

implement ingress_env(pf | name) = let
    val v = c_getenv_opt(name)
in
    if stropt_is_none(v) then
        EnvUnset()
    else let
        val s = stropt_unsome(v)
    in
        if string_isnot_empty(s) then
            EnvSet(s)
        else
            EnvEmpty()
    end
end

(* The log line of a rejected variable: kind env.<name>, written without building the kind. *)
fun env_reject(name: string, e: IngressError, fallback: string): void =
    ingress_reject_in("env.", name, e, fallback)

(* The variable's value without a box: the switch and byte count readers allocate nothing,
   because the arena's settings are read with them before the first allocation. *)
fun env_value(name: string): Stropt0 = c_getenv_opt(name)

(* "1" on, "0" off, anything else (the empty value included) no switch. *)
fun switch_value(
    pf: !Ingress | name: string,
    v: string,
    unset_value: bool,
    fallback: string
): bool =
    if c_strcmp(v, "1") = 0 then
        true
    else if c_strcmp(v, "0") = 0 then
        false
    else let
        val () = env_reject(name, IngressMalformed(), fallback)
    in
        unset_value
    end

implement ingress_env_switch(pf | name, unset_value, fallback) = let
    val v = env_value(name)
in
    if stropt_is_none(v) then
        unset_value
    else
        switch_value(pf | name, stropt_unsome(v), unset_value, fallback)
end

typedef ByteCount = [b:nat | b <= INGRESS_ENV_BYTES_MAX] llint(b)

(* How reading a count ended: with its digits, or why it is no count. *)
datatype ScanEnd =
    | ScanDigits
    | ScanNotDigits
    | ScanTooBig

(* The outcome of reading a count: how it ended and the bytes it holds (0 when it is none). *)
typedef BytesScan = @{
    how = ScanEnd,
    bytes = ByteCount
}

fun no_count(how: ScanEnd): BytesScan = @{how = how, bytes = 0LL}

(* The largest count that may still take the digit d: (INGRESS_ENV_BYTES_MAX - d) / 10, so
   that count * 10 + d stays within INGRESS_ENV_BYTES_MAX. *)
fn digit_room{d:nat | d <= 9}(
    d: llint(d)
):<> [m:nat | 10 * m + d <= INGRESS_ENV_BYTES_MAX] llint(m) = let
    prval () = quotient_mul_le{INGRESS_ENV_BYTES_MAX - d}{10}()
    prval () = quotient_le{INGRESS_ENV_BYTES_MAX - d,10}()
in
    (INGRESS_ENV_BYTES_MAX - d) / 10LL
end

(* acc followed by the digits of s[i..n): one character per step, so the walk ends at the
   string end. A character that is not a digit is malformed; a count that would pass
   INGRESS_ENV_BYTES_MAX is out of range (checked before the multiplication). *)
fun bytes_scan{n:nat}{i:nat | i <= n} .<n-i>. (
    s: string(n),
    n: size_t(n),
    i: size_t(i),
    acc: ByteCount
): BytesScan =
    if i < n then let
        val c = ingress_int(char2int0(string_get_at(s, i)))
    in
        if c < 48 then
            no_count(ScanNotDigits())
        else if c > 57 then
            no_count(ScanNotDigits())
        else let
            val d = llint_of_int(c - 48)
        in
            if acc > digit_room(d) then
                no_count(ScanTooBig())
            else
                bytes_scan(s, n, succ(i), acc * 10LL + d)
        end
    end else
        @{how = ScanDigits(), bytes = acc}

fun bytes_not_given(): EnvBytes = @{given = false, bytes = 0LL}

fun bytes_value{n:nat}(pf: !Ingress | name: string, v: string(n), fallback: string): EnvBytes = let
    val scan = (
        if string_is_empty(v) then
            no_count(ScanNotDigits())
        else
            bytes_scan(v, string1_length(v), i2sz(0), 0LL)
    ): BytesScan
in
    case+ scan.how of
    | ScanDigits() => @{given = true, bytes = scan.bytes}
    | ScanNotDigits() => let
            val () = env_reject(name, IngressMalformed(), fallback)
        in
            bytes_not_given()
        end
    | ScanTooBig() => let
            val () = env_reject(name, IngressOutOfRange(), fallback)
        in
            bytes_not_given()
        end
end

implement ingress_env_bytes(pf | name, fallback) = let
    val v = env_value(name)
in
    if stropt_is_none(v) then
        bytes_not_given()
    else
        bytes_value(pf | name, stropt_unsome(v), fallback)
end

implement ingress_env_path(pf | name, fallback) =
    case+ ingress_env(pf | name) of
    | ~EnvUnset() => ""
    | ~EnvSet(v) => v
    | ~EnvEmpty() => let
            val () = env_reject(name, IngressMalformed(), fallback)
        in
            ""
        end

(* A reading of the monotonic clock: a natural 64-bit count of nanoseconds (os/fs.sats, mono_ns).
   Its whole seconds and the nanoseconds past them are proven quotient and remainder; the
   seconds must stay at most 2^31 - 1 (about 68 years of uptime), so the Instant rebuilt from
   them is proven to lie in 0..INSTANT_MAX. A reading past that cannot be a time: it is rejected
   and read as 0 (fallback clock_zero). *)
fun tick_of{v:nat | v <= I64_MAX}(t: llint(v)): Tick = let
    val seconds = t / 1000000000LL
    val nanoseconds = t % 1000000000LL
    prval () = quotient_le{v,1000000000}()
in
    if seconds > 2147483647LL then let
        val () = ingress_reject("clock", IngressOutOfRange(), "clock_zero")
    in
        @{seconds = 0, nanos = 0}
    end else
        @{seconds = int_of_llint(seconds), nanos = int_of_llint(nanoseconds)}
end

fun instant_of(k: Tick): Instant = llint_of_int(k.seconds) * 1000000000LL + llint_of_int(k.nanos)

fun clock_read(): Instant = instant_of(tick_of(mono_ns()))

implement ingress_tick(pf | ) = tick_of(mono_ns())

implement ingress_now(pf | ) = clock_read()

(* /proc/self/status reports 0 when it has no VmRSS line; a negative count is no size: it is
   rejected and read as 0 (fallback rss_zero). *)
implement ingress_rss_kb(pf | ) = let
    val k = ingress_int(rss_kb())
in
    if k < 0 then let
        val () = ingress_reject("process.rss_kb", IngressOutOfRange(), "rss_zero")
    in
        0
    end else
        k
end

implement ingress_pause(pf | microseconds) =
    if microseconds <= 0 then
        ()
    else let
        val slept = os_pause_microseconds(microseconds)
    in
        if slept < 0 then
            println!("event=ingress_pause status=failed result=", slept)
        else
            ()
    end

implement ingress_open_url(pf | url) = fs_open_url(url)

implement ingress_cwd(pf | ) = let
    val b = buf_make(4096)
    val ok = c_cwd_buf(b, 4095)
in
    if ieq(ok, 1) then let
        val () = buf_trim_nul(b)
        val () = buf_terminate(b)
    in
        Some_vt(b)
    end else let
        val () = buf_free(b)
    in
        None_vt()
    end
end

implement ingress_instance_lock(pf | path) = let
    var owner: int = 0
    val fd = fs_instance_lock(path, owner)
    val pid = ingress_int(owner)
in
    if fd >= 0 then
        LockHeld(fd)
    else if ieq(fd, ~1) then let
        val owner = (if pid > 0 then Some_vt(pid) else None_vt()): Option_vt(Nat)
    in
        LockBusy(owner)
    end else
        LockUnavailable()
end

implement ingress_instance_release(pf | lock) =
    case+ lock of
    | ~LockHeld(fd) => fs_instance_unlock(fd)
    | ~LockBusy(pid) => (
            case+ pid of
              ~Some_vt(_) => ()
            | ~None_vt() => ()
        )
    | ~LockUnavailable() => ()

implement ingress_font_path(pf | q) = let
    val b = buf_make(512)
    val ok = (
        case+ q of
        | FontQueryMono() => c_fc_font_buf(b, 511)
        | FontQueryArabic() => c_fc_arabic_font_buf(b, 512)
    ): int
in
    if ieq(ok, 1) andalso not(cstr_is_empty(buf_cstr(b))) then
        FontPathFound(b)
    else let
        val () = buf_free(b)
    in
        FontPathNone()
    end
end

(* Without HOME the configuration directory is made under the working directory:
   that fallback is named and logged. *)
fun config_home(pf: !Ingress | ): string =
    case+ ingress_env(pf | "HOME") of
    | ~EnvSet(v) => v
    | ~EnvEmpty() => let
            val () = env_reject("HOME", IngressMalformed(), "config_dir_working_directory")
        in
            ""
        end
    | ~EnvUnset() => let
            val () = env_reject("HOME", IngressMissing(), "config_dir_working_directory")
        in
            ""
        end

implement ingress_config_dir(pf | dst) = let
    val () = buf_clear(dst)
    val override = ingress_env_path(pf | "ANTHRACITE_CONFIG_DIR", "config_dir_home")
in
    if not(cstr_is_empty(override)) then let
        val () = push_str(dst, override)
    in
        ensure_dir_at(buf_cstr(dst))
    end else
        home_config_dir(dst, config_home(pf | ))
end

(* A worker's capability opens the same door for the job it was granted for: its requests
   are fulfilled by the same interpreter (ingress_need.dats) under it. *)
implement ingress_worker_answer(w | n) = let
    prval pf = unit_v()
    val a = ingress_answer(pf | n)
    prval unit_v() = pf
in
    a
end

implement ingress_worker_answer_all(w | xs) = let
    prval pf = unit_v()
    val a = ingress_answer_all(pf | xs)
    prval unit_v() = pf
in
    a
end

implement ingress_worker_env_path(w | name, fallback) = let
    prval pf = unit_v()
    val v = ingress_env_path(pf | name, fallback)
    prval unit_v() = pf
in
    v
end
