#define ATS_DYNLOADFLAG 0

staload "foundation/arith.sats"

fun ast_expect(src: string, want: string):<1> bool
(* The seed is a number below 2^31 (0 runs as 12345); a negative step count is rejected visibly and
   the run reports false. *)
fun ast_fuzz{s:int}(seed: [n:nat | n <= I32_MAX] int(n), steps: int(s)):<1> bool
(* 1 when every check passed, else 0. *)
fun ast_selftest():<1> [r:int | 0 <= r; r <= 1] int(r)
