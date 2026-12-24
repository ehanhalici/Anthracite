(* Contracts of the arena's configuration (core_runtime/kernel/arena.sats arena_configure,
   core_runtime/arena_config.sats). One process per mode, because the arena opens once:
   - disabled: arena_configure with enabled = false is the first call and opens the arena
     (true); every allocation then goes to libc (no reservation, libc fallbacks counted); a
     second arena_configure is refused (false).
   - late: an allocation comes first (the arena opens with its defaults); arena_config_apply
     is then refused and logs event=arena_config status=rejected reason=already_started; the
     environment the driver set (ANTHRACITE_ARENA=0) is not used: the arena stays on.
   - env: the shell's path of src/main.dats: the variables are read through Ingress and
     applied before any allocation, so arena_configure must win (opened=1: the readers
     allocate nothing). The line reports the configuration and what the arena did with it
     (enabled, reservation, whether the first commit was faulted in by the prefault
     thread: resident memory at least PREFAULT_SEEN_KB within PREFAULT_WAIT_STEPS steps);
     run_arena_config_contracts.cmake checks it for each environment. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "os/cstr.sats"
staload "os/process.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "core_runtime/kernel/arena.sats"
staload "core_runtime/arena_config.sats"

(* arena_stat fields (arena.sats) *)
macdef STAT_RESERVED = 0
macdef STAT_LIBC_FALLBACKS = 5
macdef STAT_ENABLED = 6

(* The prefault thread faults in the first commit (100 MiB); the process itself stays far
   below 64 MiB, so reaching it means the prefault ran. Waited for in 100 ms steps, 5 s at
   most (the prefault takes some tens of ms). *)
macdef PREFAULT_SEEN_KB = 65536
macdef PREFAULT_WAIT_STEPS = 50
macdef PREFAULT_WAIT_US = 100000

fun allocate_some(): void = let
    val b = buf_make(4096)
in
    buf_free(b)
end

fun stat_is(field: int, want: llint): bool = g0int_eq(arena_stat(field), want)

fun disabled_mode(): Nat = let
    val off = @{enabled = false, reserve_cap = ARENA_RESERVE_AUTO, prefault = false}
    val opened = test_miss(arena_configure(off))
    val fallbacks_before = arena_stat(STAT_LIBC_FALLBACKS)
    val () = allocate_some()
    val libc = test_miss(g0int_gt(arena_stat(STAT_LIBC_FALLBACKS), fallbacks_before))
    val not_enabled = test_miss(stat_is(STAT_ENABLED, 0LL))
    val no_reserve = test_miss(stat_is(STAT_RESERVED, 0LL))
    val again = test_miss(not(arena_configure(arena_config_default())))
in
    (opened + libc) + (not_enabled + no_reserve + again)
end

fun late_mode(pf: !Ingress | (*none*) ): Nat = let
    val () = allocate_some()
    val () = arena_config_apply(arena_config_read(pf | ))
    val () = allocate_some()
in
    test_miss(stat_is(STAT_ENABLED, 1LL))
end

(* Resident memory reached PREFAULT_SEEN_KB within the wait. *)
fun prefault_seen{n:nat} .<n>. (pf: !Ingress | left: int(n)): bool =
    if ingress_rss_kb(pf | ) >= PREFAULT_SEEN_KB then
        true
    else if left = 0 then
        false
    else let
        val () = ingress_pause(pf | PREFAULT_WAIT_US)
    in
        prefault_seen(pf | left - 1)
    end

fun flag(b: bool): int = if b then 1 else 0

fun env_mode(pf: !Ingress | (*none*) ): Nat = let
    val config = arena_config_read(pf | )
    val opened = arena_configure(config)
    val () = allocate_some()
    val prefaulted = prefault_seen(pf | PREFAULT_WAIT_STEPS)
    val () = println!(
        "event=arena_config_contract mode=env opened=",
        flag(opened),
        " config_enabled=",
        flag(config.enabled),
        " config_cap=",
        config.reserve_cap,
        " config_prefault=",
        flag(config.prefault),
        " enabled=",
        arena_stat(STAT_ENABLED),
        " reserved=",
        arena_stat(STAT_RESERVED),
        " prefaulted=",
        flag(prefaulted)
    )
in
    test_miss(opened)
end

fun run_mode(pf: !Ingress | mode: string): Nat =
    if c_strcmp(mode, "disabled") = 0 then
        disabled_mode()
    else if c_strcmp(mode, "late") = 0 then
        late_mode(pf | )
    else if c_strcmp(mode, "env") = 0 then
        env_mode(pf | )
    else
        1

implement main0() = let
    val (pf | ()) = ingress_open()
    val mode = argument_at(1)
    val errors = run_mode(pf | mode)
    prval () = ingress_close(pf)
    val () = println!("event=arena_config_contracts mode=", mode, " errors=", errors)
in
    if errors > 0 then exit(1) else ()
end
