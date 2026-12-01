#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

(* Must be rejected (ADD_FITS): a reaches I32_MAX, so a + 1 can overflow. *)
fn rejected_add{a:nat | a <= I32_MAX}(a: int(a)): int = a + 1
