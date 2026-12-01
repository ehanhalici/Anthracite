#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

(* Must be rejected (DIV_FITS): the divisor d may be 0. *)
fn rejected_div{a,d:int}(a: int(a), d: int(d)): I32 = arith_div(a, d)
