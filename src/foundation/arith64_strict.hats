(* Proven 64-bit arithmetic for one file: the llint counterpart of foundation/arith.sats and
   arith_strict.hats, for the counters, clocks and byte totals of the runtime kernel (C long cells,
   the same 64-bit width as an llint). After this include, + - * / % on an indexed llint are the
   proven operations of src/airlock.sats (llint_add, llint_sub, llint_mul, llint_ndiv, llint_nmod):
   each call states, as a constraint the type checker discharges, that its exact result fits a
   signed 64-bit llint (ADD64_FITS, SUB64_FITS, MUL64_FITS of foundation/doc_pixel.sats; a natural
   dividend over a positive divisor for / and %). A call that type-checks needs no run-time
   overflow test, so it compiles to the prelude's unchecked int64 instruction; the trust behind
   that lowering, "a C long long is 64 bits", is listed by name in tools/lint/tcb.toml
   (c_long_long_is_64_bits). The same operators on an unindexed llint are a type error. int keeps
   its own operators (foundation/arith_strict.hats for the proven ones). *)
#ifndef ANTHRACITE_ARITH64_STRICT_HATS
#define ANTHRACITE_ARITH64_STRICT_HATS

staload "airlock.sats"
staload "foundation/doc_pixel.sats"

(* Any 64-bit value: what a C long or long long cell holds when nothing more is known of it. *)
typedef I64 = [v:int | I64_MIN <= v; v <= I64_MAX] llint(v)

(* A count a run accumulates (calls, bytes, nanoseconds), at most 2^54: 18 PB, or 208 days of
   nanoseconds, which no session reaches; 128 of them, and the difference of two such sums, still
   fit 64 bits. A count past it stays there (clamp: count64_add, count64_of). *)
stadef COUNT64_MAX = 18014398509481984

macdef COUNT64_MAX_VALUE = 18014398509481984LL

typedef Count64 = [v:nat | v <= COUNT64_MAX] llint(v)

overload +with llint_add of 30
overload -with llint_sub of 30
overload * with llint_mul of 30
overload / with llint_ndiv of 30
overload % with llint_nmod of 30

(* Rejected-by-construction targets for the operators on an unindexed llint: an operand without a
   range the solver could check cannot be proven. They match plain llint only after the indexed
   ones above failed to match; the guard has no solution, so no call type-checks and none ever
   reaches C (they have no implementation on purpose). *)
extern fun arith64_unproven_add{z:int | z < 0; z > 0}(a: llint, b: llint):<> llint
extern fun arith64_unproven_sub{z:int | z < 0; z > 0}(a: llint, b: llint):<> llint
extern fun arith64_unproven_mul{z:int | z < 0; z > 0}(a: llint, b: llint):<> llint
extern fun arith64_unproven_div{z:int | z < 0; z > 0}(a: llint, b: llint):<> llint
extern fun arith64_unproven_mod{z:int | z < 0; z > 0}(a: llint, b: llint):<> llint

overload +with arith64_unproven_add of 25
overload -with arith64_unproven_sub of 25
overload * with arith64_unproven_mul of 25
overload / with arith64_unproven_div of 25
overload % with arith64_unproven_mod of 25

(* a + d, held at COUNT64_MAX (clamp, see COUNT64_MAX). *)
fn count64_add{a,d:nat | a <= COUNT64_MAX; d <= COUNT64_MAX}(a: llint(a), d: llint(d)):<> Count64 =
    if a > COUNT64_MAX_VALUE - d then
        COUNT64_MAX_VALUE
    else
        a + d

(* A 64-bit reading taken as a count: below 0 is 0, past COUNT64_MAX is COUNT64_MAX (clamp). *)
fn count64_of(v: I64):<> Count64 =
    if v < 0LL then
        0LL
    else if v > COUNT64_MAX_VALUE then
        COUNT64_MAX_VALUE
    else
        v

#endif
