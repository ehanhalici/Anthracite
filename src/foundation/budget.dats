(* The template bodies of the work budget (foundation/budget.sats). The step is arith_sub of
   airlock.sats called by name, never the operator, so a user file that includes
   arith_strict.hats instantiates the same unchecked int32 subtraction (n > 0: it fits). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/budget.sats"

implement{} budget_make(n) = @{budget_steps = n}

implement{} budget_left(b) = b.budget_steps

implement{} budget_check(b) =
    if b.budget_steps > 0 then
        BudgetLeft()
    else
        BudgetExhausted()

implement{} budget_spend(b) = @{budget_steps = arith_sub(b.budget_steps, 1)}
