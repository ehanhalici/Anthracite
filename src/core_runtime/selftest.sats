staload "foundation/instant.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "win/win.sats"
staload "gfx/gfx.sats"

(* 1 when every self-test check passed, else 0. The renderer is closed here: what is left after it is what
   the program holds besides its drawing. *)
fun runtime_selftest(
    pf: !Ingress | p: !Plat,
    r: Rend,
    started_at: Instant
):<1> [r:nat | r <= 1] int(r)
(* Compare tracked Buf bytes with a caller snapshot at the same owner boundary: 1 when equal, else 0. *)
fun runtime_selftest_memory_check(before: [n:nat] int(n)):<1> [r:nat | r <= 1] int(r)
