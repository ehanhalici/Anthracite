#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os/path_words.sats"
staload "os/desktop.sats"
staload "os/instance_lock.sats"
staload "os/cstr.sats"
staload "data_text/source/text_source.sats"
staload "data_ast/document/doc.sats"
staload "data_font/resources/font_embedded.sats"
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

(* The one reader (os/files.sats text_file_read_max) under the capability: absent is not a
   failure; a file above limit is TooLarge; anything else that fails is IoFailed. *)
fun read_checked{l:int}(path: string, limit: int(l)): FileRead =
    case+ text_file_read_max(path, limit) of
    | ~TextFile(b) => FileBytes(b)
    | ~TextFileError(e) =>
        if not(path_exists(path)) then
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

(* A file the program carries in itself. *)
fun read_embedded{l:int}(path: string, limit: int(l)): FileRead =
    case+ embedded_font_read(path) of
    | ~EmbeddedImage(b) =>
        if buf_len(b) > limit then let
            val () = buf_free(b)
        in
            FileRejected(IngressTooLarge())
        end else
            FileBytes(b)
    | ~EmbeddedAbsent() => FileMissing()
    | ~EmbeddedNoTable() => FileMissing()
    | ~EmbeddedNegativeSize() => FileRejected(IngressOutOfRange())

fun is_embedded(path: string): bool =
    if embedded_font_is_ref(path) then
        embedded_font_find(path) >= 0
    else
        false

implement ingress_read_file(pf | path, limit) =
    if is_embedded(path) then
        read_embedded(path, limit)
    else
        read_checked(path, limit)

(* The note's unsaved copy (os/files.sats vfs_name_of) is read in its
   place when it exists and is not empty, as doc_load does. *)
fun note_source(path: string, vfs: !Buf): string = let
    val vp = buf_cstr(vfs)
in
    if file_size(vp) > 0 then vp else path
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
    val vfs = vfs_name_of(path)
    val r = read_note_at(note_source(path, vfs))
    val () = buf_free(vfs)
in
    r
end

implement ingress_stat(pf | path) = let
    val size = file_size(path)
in
    if path_is_dir(path) then
        StatDir()
    else if not(path_exists(path)) then
        StatMissing()
    else if size >= 0 then
        StatFile(size)
    else
        StatFileUnsized(IngressOutOfRange())
end

implement ingress_is_dir(pf | path) = path_is_dir(path)

implement ingress_exists(pf | path) = path_exists(path)

implement ingress_dir_open(pf | path) = let
    var d: ptr?
in
    case+ open_dir(path, d) of
    | ~DirIsAbsent() => IngressDirAbsent()
    | ~DirNotOpened(e) => IngressDirRefused(e)
    | ~DirIsOpen() => let
            var parent = buf_make(64)
            val () = buf_push_cstr(parent, path)
        in
            IngressDirOpened(IngressDirOf(d, parent))
        end
end

(* An entry whose kind the directory does not report is asked of the file system by its full path. *)
fun entry_kind(parent: !Buf, name: !Buf, entry: DirNext): DirEntry =
    case+ entry of
    | ~DirNextEnd() => DirEnd()
    | ~DirNextFailed(e) => DirFailed(e)
    | ~DirNextSub() => DirSub()
    | ~DirNextFile() => DirFile()
    | ~DirNextUnknown() => let
            val full = child_of_name(parent, name)
            val sub = path_is_dir(buf_cstr(full))
            val () = buf_free(full)
        in
            if sub then DirSub() else DirFile()
        end

implement ingress_dir_next(pf | d, name) = let
    val+ @IngressDirOf(handle, parent) = d
    val () = buf_index_var(name)
    val () = bufn_reserve(name, DIR_NAME_BYTES)
    val room = bufn_capacity(name)
    val entry = dir_next_entry(handle, name, room)
    val () = buf_unindex_var(name)
    val () = buf_trim_nul(name)
    val r = entry_kind(parent, name, entry)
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

(* A directory another program made meanwhile is there all the same. *)
fun ensure_dir_at(path: string): Effected =
    if path_exists(path) then
        EffectDone()
    else
        case+ make_dir(path) of
        | ~EffectDone() => EffectDone()
        | ~EffectFailed(e) =>
            if path_exists(path) then
                EffectDone()
            else
                EffectFailed(e)

implement ingress_ensure_dir(pf | path) = ensure_dir_at(path)

fun push_str(b: &Buf >> Buf, s: string): void = let
    val () = buf_push_cstr(b, s)
in
    buf_terminate(b)
end

(* The folder called name in the one b names, made when it is not there; b names it from then on. An empty b is
   the working directory, an empty name the folder itself. *)
fun config_step(b: &Buf >> Buf, name: string): Effected =
    if cstr_is_empty(name) then
        EffectDone()
    else let
        val () = if buf_len(b) > 0 then push_str(b, "/") else ()
        val () = push_str(b, name)
    in
        ensure_dir_at(buf_cstr(b))
    end

(* <home>/.config, then <home>/.config/anthracite, or what the system has in the place of .config
   (home "" is the working directory). *)
fun home_config_dir(b: &Buf >> Buf, home: string): Effected = let
    val () = push_str(b, home)
    val made_config = config_step(b, settings_folder())
    val made_app = config_step(b, "anthracite")
in
    case+ made_config of
    | ~EffectDone() => made_app
    | ~EffectFailed(e) => let
            val () = effect_free(made_app)
        in
            EffectFailed(e)
        end
end

implement ingress_told(kind, r) =
    case+ r of
    | ~EffectDone() => true
    | ~EffectFailed(e) => let
            val () = ingress_reject(kind, e, "none")
        in
            false
        end

implement ingress_write_file(pf | path, b) = write_file(path, b)

implement ingress_rename(pf | src, dst) = rename_path(src, dst)

implement ingress_unlink(pf | path) = unlink_file(path)

implement ingress_mkdir(pf | path) = make_dir(path)

implement ingress_rmdir(pf | path) = remove_dir(path)

(* ---- Process ---------------------------------------------------------------- *)

implement ingress_args_of(count, first, second) =
    if count > 2 andalso cstr_same(first, "--fold-dump") then
        RunFoldDump(second)
    else if count > 1 andalso cstr_same(first, "--selftest") then
        RunSelfTest()
    else if count > 1 then
        RunNormal(Some_vt(first))
    else
        RunNormal(None_vt())

implement ingress_args(pf | ) = ingress_args_of(argument_count(), argument_at(1), argument_at(2))

implement ingress_env(pf | name) = let
    val v = environment_value(name)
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
fun env_value(name: string): Stropt0 = environment_value(name)

(* "1" on, "0" off, anything else (the empty value included) no switch. *)
fun switch_value(
    pf: !Ingress | name: string,
    v: string,
    unset_value: bool,
    fallback: string
): bool =
    if cstr_same(v, "1") then
        true
    else if cstr_same(v, "0") then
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
        val c = int_word(char2int0(string_get_at(s, i)))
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

(* A reading of the monotonic clock: a natural 64-bit count of nanoseconds (os/process.sats, mono_ns).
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
    val k = resident_kb()
in
    if k < 0 then let
        val () = ingress_reject("process.rss_kb", IngressOutOfRange(), "rss_zero")
    in
        0
    end else
        k
end

implement ingress_pause(pf | microseconds) = let
    val slept = pause_microseconds(microseconds)
in
    if slept < 0 then
        println!("event=ingress_pause status=failed result=", slept)
    else
        ()
end

implement ingress_open_url(pf | url) = open_link(url)

implement ingress_own_notes(pf | ) = let
    val folder = own_notes_folder()
in
    if stropt_is_none(folder) then
        None_vt()
    else
        Some_vt(stropt_unsome(folder))
end

implement ingress_has_folder_dialog() = has_folder_dialog()

implement ingress_folder_ask(pf | folder) = folder_ask(folder)

implement ingress_folder_refused(pf | folder) = folder_is_refused(folder)

implement ingress_cwd(pf | ) = let
    val dst = bufn_make(4096)
    val ok = working_directory(dst, 4095)
    val b = buf_index_close(dst)
in
    if ok then let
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

(* The holder of the instance lock has written its pid by then. *)
macdef LOCK_NAMED_MICROSECONDS = 50000

fun lock_answer(asked: LockTry): InstanceLock =
    case+ asked of
    | ~LockTaken(hold) => LockHeld(hold)
    | ~LockTakenBy(pid) => LockBusy((if pid > 0 then Some_vt(pid) else None_vt()): Option_vt(Nat))
    | ~LockNoFile() => LockUnavailable(IngressIoFailed())

implement ingress_instance_lock(pf | path) =
    case+ instance_lock(path) of
    | ~LockTakenBy(_) => let
            (* the file names its holder just after the lock is taken: a pid read at once may be that of
               the holder before, or none *)
            val () = ingress_pause(pf | LOCK_NAMED_MICROSECONDS)
        in
            lock_answer(instance_lock(path))
        end
    | ~LockTaken(hold) => LockHeld(hold)
    | ~LockNoFile() => LockUnavailable(IngressIoFailed())

implement ingress_instance_release(pf | lock) =
    case+ lock of
    | ~LockHeld(hold) => instance_unlock(hold)
    | ~LockBusy(pid) => (
            case+ pid of
              ~Some_vt(_) => ()
            | ~None_vt() => ()
        )
    | ~LockUnavailable(_) => ()

implement ingress_font_path(pf | q) = let
    val dst = bufn_make(512)
    val ok = (
        case+ q of
        | FontQueryMono() => mono_font_file(dst, 511)
        | FontQueryArabic() => arabic_font_file(dst, 512)
    ): bool
    val b = buf_index_close(dst)
in
    if ok andalso not(cstr_is_empty(buf_cstr(b))) then
        FontPathFound(b)
    else let
        val () = buf_free(b)
    in
        FontPathNone()
    end
end

(* Without the variable of the settings (HOME) the configuration directory is made under the working
   directory: that fallback is named and logged. *)
fun config_home(pf: !Ingress | ): string = let
    val variable = settings_variable()
in
    case+ ingress_env(pf | variable) of
    | ~EnvSet(v) => v
    | ~EnvEmpty() => let
            val () = env_reject(variable, IngressMalformed(), "config_dir_working_directory")
        in
            ""
        end
    | ~EnvUnset() => let
            val () = env_reject(variable, IngressMissing(), "config_dir_working_directory")
        in
            ""
        end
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
