#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "core_platform/platform.sats"
staload "core_platform/input.sats"
staload "core_runtime/platform_wait.sats"

implement platform_wait_logged(pf | p, ms) = let
    val ready = ingress_wait(pf | p, ms)
in
    if ready < 0 then
        println!("event=plat_wait status=failed result=", ready)
    else
        ()
end

fun drain{k:nat} .<k>. (pf: !Ingress | left: int(k), p: !Plat):<1> void =
    if left = 0 then
        ()
    else if ingress_pending(pf | p) = 0 then
        ()
    else let
        val () = ingress_event_free(ingress_next_event(pf | p))
    in
        drain(pf | left - 1, p)
    end

implement platform_drain(pf | left, p) = drain(pf | left, p)
