#ifndef ANTHRACITE_TEST_ERRORS_HATS
#define ANTHRACITE_TEST_ERRORS_HATS

staload "airlock.sats"

(* Test error counts are carried as prelude `Nat` from the first `var errors: Nat`
   to the contract's `[n:nat] int(n)` result: every helper that adds to a count
   returns `Nat`, so no count is ever narrowed at run time. *)

(* One error for a failed check, none for a passed one; the range lets accumulators
   stay proven natural numbers. *)
fun test_miss(ok: bool): [x:nat | x <= 1] int(x) = if ok then 0 else 1

#endif
