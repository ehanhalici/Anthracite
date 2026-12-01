#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "os/cstr.sats"
staload "mem.sats"
staload "core_platform/platform.sats"
staload "core_render/render.sats"
staload "core_render/gl.sats"
staload "core_runtime/selftest.sats"
staload "core_runtime/application.sats"
staload "core_runtime/performance.sats"
staload "core_runtime/workers.sats"
staload "core_runtime/worker_config.sats"
staload "core_runtime/arena_config.sats"
staload "data_ast/document/doc.sats"
staload "foundation/instant.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"

(* How the session runs, from the arguments (ingress_args). The vault argument is the
   first argument when one was given (VaultGiven: given is true). *)
datatype Session =
      SessionNormal
    | SessionSelfTest

typedef VaultArgument = @{
    given = bool,
    path = string
}

fun run_display(
    pf: !Ingress | p: Plat,
    started_at: Instant,
    mode: Session,
    vault: VaultArgument
): void = let
    val before = mem_live()
    val r = rend_open()
    val () = rend_set_clock(r, ingress_clock(pf | ))
    val selftest = (
        case+ mode of
          SessionSelfTest() => true
        | SessionNormal() => false
    ): bool
    val ok =
        if selftest then
            runtime_selftest(pf | p, r, started_at)
        else
            application_run(pf | p, r, vault.given, vault.path)
    val () = rend_close(r)
    val memory_ok =
        if selftest then
            runtime_selftest_memory_check(before)
        else
            1
    val () = plat_close(p)
in
    if ieq(ok, 0) orelse ieq(memory_ok, 0) then
        exit(1)
    else
        ()
end

fun start_application(pf: !Ingress | mode: Session, vault: VaultArgument): void = let
    val t0 = ingress_now(pf | )
    val p = plat_open()
in
    if not(plat_ok(p)) then let
        val () = println!("event=display_error status=failed error=cannot_open_display")
        val () = plat_close(p)
    in
        exit(1)
    end else
        run_display(pf | p, t0, mode, vault)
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
    | LockUnavailable() => ()

fun lock_dir_path(pf: !Ingress | base: &Buf >> Buf, ok: bool): InstanceLock =
    if not(ok) then
        LockUnavailable()
    else let
        val lock_suf = "/instance.lock"
        val () = buf_append(base, c_str_ptr(lock_suf), sz2i(string1_length(lock_suf)))
        val path = buf_cstr(base)
        val lock = ingress_instance_lock(pf | path)
        val () = lock_reported(lock, path)
    in
        lock
    end

fun acquire_instance_lock(pf: !Ingress | ): InstanceLock = let
    var base = buf_make(256)
    val ok = ingress_config_dir(pf | base)
    val lock = lock_dir_path(pf | base, ok)
    val () = buf_free(base)
in
    lock
end

fun is_busy(lock: !InstanceLock): bool =
    case+ lock of
    | LockBusy(_) => true
    | LockHeld(_) => false
    | LockUnavailable() => false

(* A self test without its own configuration directory runs isolated: no lock. *)
fun isolated_selftest(pf: !Ingress | mode: Session): bool =
    case+ mode of
    | SessionNormal() => false
    | SessionSelfTest() => (
            case+ ingress_env(pf | "ANTHRACITE_CONFIG_DIR") of
            | ~EnvSet(_) => false
            | ~EnvEmpty() => true
            | ~EnvUnset() => true
        )

fun run_with_instance_guard(pf: !Ingress | mode: Session, vault: VaultArgument): void =
    if isolated_selftest(pf | mode) then
        start_application(pf | mode, vault)
    else let
        val lock = acquire_instance_lock(pf | )
    in
        if is_busy(lock) then let
            val () = ingress_instance_release(pf | lock)
        in
            exit(1)
        end else let
            val () = start_application(pf | mode, vault)
        in
            ingress_instance_release(pf | lock)
        end
    end

(* --fold-dump: the note comes through the door like every other note. *)
fun run_fold_dump(pf: !Ingress | path: string): void =
    case+ ingress_read_note(pf | path) of
    | ~NoteRead(note) => doc_fold_dump(path, note)
    | ~NoteMissing() => println!("fold_dump: cannot open ", path)
    | ~NoteRejected(e) => let
            val () = ingress_reject("note", e, "fold_dump_skipped")
        in
            println!("fold_dump: cannot open ", path)
        end

fun run_mode(pf: !Ingress | mode: RunMode): void =
    case+ mode of
    | ~RunFoldDump(path) => run_fold_dump(pf | path)
    | ~RunSelfTest() => run_with_instance_guard(pf | SessionSelfTest(), @{given = false, path = ""})
    | ~RunNormal(vault) => (
            case+ vault of
            | ~Some_vt(arg) =>
                run_with_instance_guard(pf | SessionNormal(), @{given = true, path = arg})
            | ~None_vt() =>
                run_with_instance_guard(pf | SessionNormal(), @{given = false, path = ""})
        )

(* The process opens its one Ingress capability here and closes it on the way out;
   readers of outside input receive it from here (src/ingress/ingress.sats). The
   arguments are parsed once, here. The arena is configured first: nothing before it
   allocates (an allocation would open the arena with its defaults). *)
implement main0() = let
    val (ingress | ()) = ingress_open()
    val () = arena_config_apply(arena_config_read(ingress | ))
    val () = performance_runtime_init()
    val () = workers_configure(worker_config_read(ingress | ))
    val () = workers_set_search_limit(worker_search_limit(ingress | ))
    val () = run_mode(ingress | ingress_args(ingress | ))
    prval () = ingress_close(ingress)
in
    ()
end
