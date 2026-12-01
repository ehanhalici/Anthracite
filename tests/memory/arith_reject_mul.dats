#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

(* Must be rejected (MUL_FITS): a product of two variables has no proven
   bound; arith_mul_bounded with static bounds is the proven form. *)
fn rejected_mul{a,b:nat | a <= 1000; b <= 1000}(a: int(a), b: int(b)): int = a * b
