#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

(* Must be rejected (ADD_FITS): the sum that checked_int.cats used to stop at run time
   (int_overflow_abort, op=add) is a type error now: INT_MAX + m for m >= 2 does not fit. *)
fn rejected_add{m:int | m >= 2}(m: int(m)): int = 2147483647 + m
