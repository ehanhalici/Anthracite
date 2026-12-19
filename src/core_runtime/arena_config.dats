#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "core_runtime/kernel/arena.sats"
staload "core_runtime/arena_config.sats"

(* A count that can hold the first commit is the cap (above the limit: the limit, logged);
   a smaller one is rejected and the reservation stays automatic. *)
fn reserve_cap_of{b:nat}(bytes: llint(b)):<1> [v:nat | v <= 68719476736] llint(v) =
    if bytes < ARENA_RESERVE_MIN then let
        val () =
            ingress_reject("env.ANTHRACITE_ARENA_MAX", IngressOutOfRange(), "arena_reserve_auto")
    in
        ARENA_RESERVE_AUTO
    end else if bytes > ARENA_RESERVE_LIMIT then let
        val () =
            ingress_reject("env.ANTHRACITE_ARENA_MAX", IngressOutOfRange(), "arena_reserve_limit")
    in
        ARENA_RESERVE_LIMIT
    end else
        bytes

fn read_reserve_cap(pf: !Ingress | (*none*) ):<1> [v:nat | v <= 68719476736] llint(v) = let
    val asked = ingress_env_bytes(pf | "ANTHRACITE_ARENA_MAX", "arena_reserve_auto")
in
    if asked.given then
        reserve_cap_of(g1int2int_lint_llint(asked.bytes))
    else
        ARENA_RESERVE_AUTO
end

implement arena_config_read(pf | ) = let
    val enabled = ingress_env_switch(pf | "ANTHRACITE_ARENA", true, "arena_on")
    val reserve_cap = read_reserve_cap(pf | )
    val no_prefault =
        ingress_env_switch(pf | "ANTHRACITE_ARENA_NO_PREFAULT", false, "arena_prefault_on")
in
    @{enabled = enabled, reserve_cap = reserve_cap, prefault = not(no_prefault)}
end

implement arena_config_apply(config) =
    if arena_configure(config) then
        ()
    else
        println!(
            "event=arena_config status=rejected reason=already_started fallback=arena_defaults"
        )
