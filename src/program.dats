(* The program from its start to its end (program.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "os/cstr.sats"
staload "mem.sats"
staload "win/win.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"
staload "core_runtime/selftest.sats"
staload "core_runtime/document_log.sats"
staload "core_runtime/fold_dump.sats"
staload "core_runtime/application.sats"
staload "core_runtime/performance.sats"
staload "core_runtime/workers.sats"
staload "core_runtime/worker_config.sats"
staload "core_runtime/arena_config.sats"
staload "foundation/instant.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "program.sats"

(* How the session runs, from the arguments (ingress_args): a normal session with the vault
   named by the first argument (when one was given), or the self test. *)
datavtype Session =
      SessionNormal of (Option_vt(string))
    | SessionSelfTest of ()

(* How the run ended. The index is the exit status of the process, the result of main. *)
datatype RunOutcomeOf(int) =
    | RunSucceeded(0)
    | RunFailed(1)

typedef RunOutcome = [c:nat | c <= 1] RunOutcomeOf(c)

fun exit_status{c:int}(outcome: RunOutcomeOf(c)): int(c) =
    case+ outcome of
    | RunSucceeded() => 0
    | RunFailed() => 1

fun session_free(mode: Session): void =
    case+ mode of
    | ~SessionNormal(vault) => (
            case+ vault of
            | ~Some_vt(_) => ()
            | ~None_vt() => ()
        )
    | ~SessionSelfTest() => ()

fun outcome_of(ok: natLte(1), memory_ok: natLte(1)): RunOutcome =
    if ok = 0 orelse memory_ok = 0 then
        RunFailed()
    else
        RunSucceeded()

(* The session in an open window with its renderer; both are closed here. The self-test leaves as many bytes as
   there were before the window: what a window holds may come late, as the keyboard map does from a compositor. *)
fun run_session(
    pf: !Ingress | p: Plat,
    r: Rend,
    started_at: Instant,
    mode: Session,
    before: Nat
): RunOutcome =
    case+ mode of
    | ~SessionSelfTest() => let
            val ok = runtime_selftest(pf | p, r, started_at)
            val () = plat_close(p)
            val memory_ok = runtime_selftest_memory_check(before)
        in
            outcome_of(ok, memory_ok)
        end
    | ~SessionNormal(vault) => let
            val ok = application_run(pf | p, r, vault)
            val () = rend_close(r)
            val () = plat_close(p)
        in
            outcome_of(ok, 1)
        end

fun run_display(
    pf: !Ingress | p: Plat,
    started_at: Instant,
    mode: Session,
    before: Nat
): RunOutcome =
    case+ rend_open(p) of
    | ~RendReady(r) => run_session(pf | p, r, started_at, mode, before)
    | ~RendRefused(_) => let
            val () = println!("event=display_error status=failed error=cannot_open_renderer")
            val () = plat_close(p)
            val () = session_free(mode)
        in
            RunFailed()
        end

fun start_application(pf: !Ingress | mode: Session): RunOutcome = let
    val t0 = ingress_now(pf | )
    val () = ingress_stop_watch(pf | )
    val before = mem_live()
in
    case+ plat_open() of
    | ~PlatReady(p) => run_display(pf | p, t0, mode, before)
    | ~PlatRefused(_) => let
            val () = println!("event=display_error status=failed error=cannot_open_display")
            val () = session_free(mode)
        in
            RunFailed()
        end
end

fun lock_reported(lock: !InstanceLock, path: string): void =
    case+ lock of
    | LockBusy(pid) => let
            val owner = (
                case+ pid of
                  Some_vt(n) => n
                | None_vt() => 0
            ): int
        in
            println!(
                "event=single_instance status=blocked reason=already_running pid=",
                owner,
                " lock_path=",
                path
            )
        end
    | LockHeld(_) => ()
    | LockUnavailable(why) => println!(
            "event=single_instance status=unavailable reason=",
            ingress_error_name(why),
            " fallback=run_without_lock"
        )

fun lock_dir_path(pf: !Ingress | base: &Buf >> Buf): InstanceLock = let
    val lock_suf = "/instance.lock"
    val () = buf_append(base, c_str_ptr(lock_suf), sz2i(string1_length(lock_suf)))
in
    ingress_instance_lock(pf | buf_cstr(base))
end

(* The lock in the configuration directory (base becomes its path); none when there is no such
   directory. *)
fun config_dir_lock(pf: !Ingress | base: &Buf >> Buf): InstanceLock =
    case+ ingress_config_dir(pf | base) of
    | ~EffectDone() => lock_dir_path(pf | base)
    | ~EffectFailed(why) => LockUnavailable(why)

fun acquire_instance_lock(pf: !Ingress | ): InstanceLock = let
    var base = buf_make(256)
    val lock = config_dir_lock(pf | base)
    val () = lock_reported(lock, buf_cstr(base))
    val () = buf_free(base)
in
    lock
end

fun is_busy(lock: !InstanceLock): bool =
    case+ lock of
    | LockBusy(_) => true
    | LockHeld(_) => false
    | LockUnavailable(_) => false

(* A self test without its own configuration directory runs isolated: no lock. *)
fun isolated_selftest(pf: !Ingress | mode: !Session): bool =
    case+ mode of
    | SessionNormal(_) => false
    | SessionSelfTest() =>
        case+ ingress_env(pf | "ANTHRACITE_CONFIG_DIR") of
        | ~EnvSet(_) => false
        | ~EnvEmpty() => true
        | ~EnvUnset() => true

(* A busy lock is released and the run fails; a held lock is released after the run (the
   release is the unlock and close the process exit would do). *)
fun run_with_instance_guard(pf: !Ingress | mode: Session): RunOutcome =
    if isolated_selftest(pf | mode) then
        start_application(pf | mode)
    else let
        val lock = acquire_instance_lock(pf | )
    in
        if is_busy(lock) then let
            val () = ingress_instance_release(pf | lock)
            val () = session_free(mode)
        in
            RunFailed()
        end else let
            val outcome = start_application(pf | mode)
            val () = ingress_instance_release(pf | lock)
        in
            outcome
        end
    end

(* --fold-dump: the note comes through the door like every other note. *)
fun run_fold_dump(pf: !Ingress | path: string): void =
    case+ ingress_read_note(pf | path) of
    | ~NoteRead(note) => let
            val () = doc_loaded_log(path)
        in
            doc_fold_dump(path, note)
        end
    | ~NoteMissing() => println!("fold_dump: cannot open ", path)
    | ~NoteRejected(e) => let
            val () = ingress_reject("note", e, "fold_dump_skipped")
        in
            println!("fold_dump: cannot open ", path)
        end

fun run_mode(pf: !Ingress | mode: RunMode): RunOutcome =
    case+ mode of
    | ~RunFoldDump(path) => let
            val () = run_fold_dump(pf | path)
        in
            RunSucceeded()
        end
    | ~RunSelfTest() => run_with_instance_guard(pf | SessionSelfTest())
    | ~RunNormal(vault) => run_with_instance_guard(pf | SessionNormal(vault))

(* The process opens its one Ingress capability here and closes it on the way out;
   readers of outside input receive it from here (src/ingress/ingress.sats). The
   arguments are parsed once, here. The arena is configured first: nothing before it
   allocates (an allocation would open the arena with its defaults). *)
fn program_started(mode_of: (!Ingress | (*none*) ) -<fun1> RunMode): RunOutcome = let
    val (ingress | ()) = ingress_open()
    val () = arena_config_apply(arena_config_read(ingress | ))
    val () = performance_runtime_init()
    val () = workers_configure(worker_config_read(ingress | ))
    val () = workers_set_search_limit(worker_search_limit(ingress | ))
    val outcome = run_mode(ingress | mode_of(ingress | ))
    prval () = ingress_close(ingress)
in
    outcome
end

implement program_run() = exit_status(program_started(ingress_args))

(* The name is fixed for the build: nobody but the Java side of the program sets it. *)
fun vault_told(pf: !Ingress | ): RunMode =
    case+ ingress_env(pf | "ANTHRACITE_ANDROID_VAULT") of
    | ~EnvSet(vault) => RunNormal(Some_vt(vault))
    | ~EnvEmpty() => RunNormal(None_vt())
    | ~EnvUnset() => RunNormal(None_vt())

implement program_run_told() = exit_status(program_started(vault_told))
