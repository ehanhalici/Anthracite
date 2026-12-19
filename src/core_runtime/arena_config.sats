(* The arena's configuration, read from the environment once by the shell (the program's
   main, right after ingress_open and before the first ATS allocation) and handed to
   arena_configure (core_runtime/kernel/arena.sats); the kernel reads no environment
   itself. The readers allocate nothing: an allocation would open the arena with its
   defaults first. A variable that is not set keeps its named default without a log; one
   that is set to a value that cannot be used is rejected (ingress_reject, kind
   env.<name>) and takes the named fallback:
     ANTHRACITE_ARENA             "1"/"0" (0: libc instead of the arena); unset or
                                  rejected: on (arena_on)
     ANTHRACITE_ARENA_MAX         the reservation in bytes, decimal digits; unset:
                                  automatic, min(RAM/4, 64 GiB); empty, not digits or not a
                                  count, or below the first commit (ARENA_RESERVE_MIN,
                                  100 MiB): automatic (arena_reserve_auto); above
                                  ARENA_RESERVE_LIMIT (64 GiB): the limit (arena_reserve_limit)
     ANTHRACITE_ARENA_NO_PREFAULT "1"/"0" (1: no background prefault of the first commit);
                                  unset or rejected: prefault on (arena_prefault_on)
   Test drivers that do not run src/main.dats open the arena with its defaults at their
   first allocation; one that needs these variables reads and applies them the same way. *)
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "core_runtime/kernel/arena.sats"

fun arena_config_read(pf: !Ingress | (*none*) ):<1> ArenaConfig
(* Opens the arena with config. When it is already open (an allocation came first), config
   is not used: event=arena_config status=rejected reason=already_started
   fallback=arena_defaults is logged. *)
fun arena_config_apply(config: ArenaConfig):<1> void
