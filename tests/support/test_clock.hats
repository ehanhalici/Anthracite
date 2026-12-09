(* The clock for harnesses that drive the core directly: a frame's time (test_now). It comes
   from ingress like the program's (ingress_now): a harness opens its own capability for it
   (tests may; in the program only src/main.dats opens one). *)
staload "foundation/instant.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"

fun test_now(): Instant = let
    val (pf | ()) = ingress_open()
    val now = ingress_now(pf | )
    prval () = ingress_close(pf)
in
    now
end
