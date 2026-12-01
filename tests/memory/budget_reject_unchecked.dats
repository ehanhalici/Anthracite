#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"

(* Must be rejected (n > 0): a budget that may be empty spends only after budget_check. *)
fn rejected_unchecked{n:nat}(b: Budget(n)): void = let
    val spent = budget_spend(b)
in
end
