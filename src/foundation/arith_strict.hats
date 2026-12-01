(* Opt-in strict arithmetic for one file: after this include, + - * / % and
   unary ~ on int are the proven operations of foundation/arith.sats (each call
   must prove that its result fits an int, and a divisor that it is positive),
   and the same operators on an unindexed int are a type error. Other types
   (size_t, lint, llint, double, float, uint) keep the prelude operators: these
   overloads do not match them. *)
#ifndef ANTHRACITE_ARITH_STRICT_HATS
#define ANTHRACITE_ARITH_STRICT_HATS

staload "airlock.sats"
staload "foundation/arith.sats"
staload _ = "foundation/arith.dats"

overload +with arith_add of 30
overload -with arith_sub of 30
overload * with arith_mul of 30
overload ~with arith_neg of 30
(* Division and remainder: a natural dividend over a positive divisor (exact
   static result). A signed one calls arith_div / arith_mod by name. *)
overload / with arith_ndiv of 30
overload % with arith_nmod of 30

(* An unindexed int operand has no range the solver could check, so an
   operation on it cannot be proven. These overloads match plain int only after
   the indexed ones above failed to match; the guard is never provable, so
   every such call is rejected at type checking (unsolved constraint). *)
overload +with arith_unproven_add of 25
overload -with arith_unproven_sub of 25
overload * with arith_unproven_mul of 25
overload / with arith_unproven_div of 25
overload % with arith_unproven_mod of 25
overload ~with arith_unproven_neg of 25

#endif
