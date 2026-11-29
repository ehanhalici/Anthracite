(* The clock for harnesses that drive the core directly: a frame's time (test_now) and the
   time source of its work budgets (test_clock). They come from ingress like the program's
   (ingress_now, ingress_clock): a harness opens its own capability for them (tests may; in
   the program only src/main.dats opens one). *)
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

fun test_clock(): Clock = let
    val (pf | ()) = ingress_open()
    val clock = ingress_clock(pf | )
    prval () = ingress_close(pf)
in
    clock
end
