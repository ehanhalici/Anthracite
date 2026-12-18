#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

(* Must be rejected (MUL_FITS): the product that checked_int.cats used to stop at run time
   (int_overflow_abort, op=mul) is a type error now: INT_MAX * m for m >= 3 does not fit. *)
fn rejected_mul{m:int | m >= 3}(m: int(m)): int = 2147483647 * m
