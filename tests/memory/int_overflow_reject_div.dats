#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

(* Must be rejected (DIV_FITS): the quotient that checked_int.cats used to stop at run time
   (int_overflow_abort, op=div) is a type error now: INT_MIN / (3 - m) is INT_MIN / -1 for m = 4. *)
fn rejected_div{m:int | m == 4}(m: int(m)): I32 = arith_div(~2147483647 - 1, 3 - m)
