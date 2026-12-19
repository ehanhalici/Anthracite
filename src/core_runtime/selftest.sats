staload "foundation/instant.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "core_platform/platform.sats"
staload "core_render/render.sats"

(* 1 when every self-test check passed, else 0. *)
fun runtime_selftest(
    pf: !Ingress | p: !Plat,
    r: !Rend,
    started_at: Instant
):<1> [r:nat | r <= 1] int(r)
(* Compare tracked Buf bytes with a caller snapshot at the same owner boundary: 1 when equal, else 0. *)
fun runtime_selftest_memory_check(before: [n:nat] int(n)):<1> [r:nat | r <= 1] int(r)
