(* Proven int arithmetic: every operation states, as a constraint the type
   checker discharges, that its exact result fits a 32-bit int. A call that
   type-checks needs no run-time overflow test, so the operations compile to
   the compiler's unchecked int32 instructions (the bindings live in the one
   boundary file, src/airlock.sats: arith_add, arith_sub, arith_mul,
   arith_neg, arith_ndiv, arith_nmod, arith_div, arith_mod). The trust
   behind that lowering, "a C int is 32 bits", is listed by name in
   tools/lint/tcb.toml.

   Size class: byte and element counts and offsets are Sz (<= 2^30 - 1), so the
   sum of two Sz values still fits an int.

   Opt in per file with #include "foundation/arith_strict.hats": it puts these
   operations on + - * / % and unary ~ ahead of the prelude for int, and makes
   the same operators on an unindexed int a type error. *)

stadef I32_MIN = ~2147483648
stadef I32_MAX = 2147483647
stadef SZ_MAX = 1073741823

(* The same bound as a value, for the one run-time test that admits a size. *)
macdef SZ_MAX_VALUE = 1073741823

typedef I32 = [i:int | I32_MIN <= i; i <= I32_MAX] int(i)
typedef Sz = [n:nat | n <= SZ_MAX] int(n)
typedef SzLte(m:int) = [n:nat | n <= m; n <= SZ_MAX] int(n)

(* The exact no-overflow conditions. The first two cases need no bound: every
   dynamic int value is a 32-bit int, so a sum of operands of opposite signs,
   or a difference of operands of the same sign, lies between two
   representable values. The last case is the general one. *)
stadef ADD_FITS(a:int,b:int) =
    (a >= 0 && b <= 0) || (a <= 0 && b >= 0) || (I32_MIN <= a + b && a + b <= I32_MAX)
stadef SUB_FITS(a:int,b:int) =
    (a >= 0 && b >= 0) || (a < 0 && b <= 0) || (I32_MIN <= a - b && a - b <= I32_MAX)
(* A product the solver can decide: one factor is a constant (linear term), or
   the bound lemma below has stated the range of the product term. *)
stadef MUL_FITS(a:int,b:int) = I32_MIN <= a * b && a * b <= I32_MAX
(* A signed quotient or remainder: a nonzero divisor, and not MIN / -1. *)
stadef DIV_FITS(a:int,b:int) = b != 0 && (a != I32_MIN || b != ~1)

(* A variable-by-variable product under static magnitude bounds A and B given
   at the call: |a| <= A, |b| <= B and A*B <= I32_MAX prove that the result
   fits; MUL relates it to the factors for later proofs. *)
fun{} arith_mul_bounded{A,B:nat | A * B <= I32_MAX}{a,b:int | ~A <= a; a <= A; ~B <= b; b <= B}(
    a: int(a),
    b: int(b)
):<> [c:int | ~(A * B) <= c; c <= A * B] (MUL(a, b, c) | int(c))

(* Naturals below their bounds have a product below the product of the
   bounds (proven in arith.dats). *)
prfun arith_mul_nat_bound{A,B:nat}{a,b:nat | a <= A; b <= B}{c:int}(
    pf: MUL(a, b, c)
): [0 <= c; c <= A * B] void

(* The bound lemma behind arith_mul_bounded: each sign case is a product of
   two naturals below their bounds (proven once in arith.dats). *)
prfun arith_mul_bound_lemma{A,B:nat}{a,b,c:int | ~A <= a; a <= A; ~B <= b; b <= B}(
    pf: MUL(a, b, c)
): [~(A * B) <= c; c <= A * B] void

(* Rejected-by-construction targets for the operators on an unindexed int,
   used only by arith_strict.hats: the guard has no solution, so no call
   type-checks and none ever reaches C (they have no implementation on
   purpose). *)
fun arith_unproven_add{z:int | z < 0; z > 0}(a: int, b: int):<> int
fun arith_unproven_sub{z:int | z < 0; z > 0}(a: int, b: int):<> int
fun arith_unproven_mul{z:int | z < 0; z > 0}(a: int, b: int):<> int
fun arith_unproven_div{z:int | z < 0; z > 0}(a: int, b: int):<> int
fun arith_unproven_mod{z:int | z < 0; z > 0}(a: int, b: int):<> int
fun arith_unproven_neg{z:int | z < 0; z > 0}(a: int):<> int
