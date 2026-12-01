#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"

(* Must be rejected (n > 0): an empty budget cannot spend a step. *)
fn rejected_zero(): void = let
    val spent = budget_spend(budget_make(0))
in
end
