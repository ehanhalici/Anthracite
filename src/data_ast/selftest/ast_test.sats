#define ATS_DYNLOADFLAG 0

fun ast_expect(src: string, want: string): bool
(* A negative step count is rejected visibly and the run reports false. *)
fun ast_fuzz(seed: int, steps: int): bool
(* 1 when every check passed, else 0. *)
fun ast_selftest(): [r:int | 0 <= r; r <= 1] int(r)
