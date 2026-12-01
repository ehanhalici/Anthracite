#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

(* Must be rejected: an unindexed int has no range to prove, so + on it
   resolves to arith_unproven_add, whose guard has no solution. *)
fn rejected_plain(a: int, b: int): int = a + b
