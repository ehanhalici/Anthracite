(* Airlock: the single trusted boundary where dynamic integers enter the
   statically indexed core. The declared type is the proof obligation;
   airlock.cats checks the value at run time so the claim holds whenever the
   program continues. Keep this file the only place that crosses the boundary. *)

%{#
#include "airlock.cats"
%}

staload "foundation/arith.sats"
staload "foundation/doc_pixel.sats"

fun airlock_pos(n: int): [m:pos] int(m) = "mac#anth_airlock_pos"
(* Postiats 0.4.2 declares llint -> int but omits its C implementation.
   Only numeric representation crosses here; overflow policy stays in ATS. *)
fun airlock_i32(value: llint): int = "mac#anth_airlock_i32"

(* Termination primitives: the only declarations bound to anth_die_* (ATS008).
   Each one prints event=recursion_fuel status=failed and calls abort(), so it
   never returns; a result type is only what the call site needs to type-check.
   Exhausted-budget helpers are ordinary ATS functions over these. *)
fun anth_die_void(): void = "mac#anth_die_void"
fun anth_die_int(): int = "mac#anth_die_int"
fun anth_die_bool(): bool = "mac#anth_die_bool"
fun anth_die_box{a:vtype}():<!wrt> a = "mac#anth_die_box"

(* Index lift without a run-time check: [i:int] int(i) carries no fact about
   the value, so callers must still test every bound they rely on (ATS004). The lift is the
   identity (no check, no effect), so a pure function may call it. *)
fun airlock_int(x: int):<> [i:int] int(i) = "mac#anth_airlock_int"
fun airlock_int0{i:int}(x: int(i)): int = "mac#anth_airlock_int"
fun airlock_string(s: string): [n:nat] string(n) = "mac#anth_airlock_int"

(* Proven int arithmetic (foundation/arith.sats): the type is the no-overflow
   proof, so each operation is the compiler's unchecked int32 instruction of
   the prelude (no checked_int.cats routing, no new C). The lowering trusts
   that a C int is 32 bits (tools/lint/tcb.toml, c_int_is_32_bits). *)
fun arith_add{a,b:int | ADD_FITS(a,b)}(
    a: int(a),
    b: int(b)
):<> int(a + b) = "mac#atspre_g0int_add_int32"
fun arith_sub{a,b:int | SUB_FITS(a,b)}(
    a: int(a),
    b: int(b)
):<> int(a - b) = "mac#atspre_g0int_sub_int32"
fun arith_mul{a,b:int | MUL_FITS(a,b)}(
    a: int(a),
    b: int(b)
):<> int(a * b) = "mac#atspre_g0int_mul_int32"
fun arith_neg{a:int | a > I32_MIN}(a: int(a)):<> int(~a) = "mac#atspre_g0int_neg_int32"
(* Natural quotient and remainder by a positive divisor: exact static result. *)
fun arith_ndiv{a,b:int | a >= 0; b > 0}(
    a: int(a),
    b: int(b)
):<> int(ndiv(a, b)) = "mac#atspre_g0int_div_int32"
fun arith_nmod{a,b:int | a >= 0; b > 0}(
    a: int(a),
    b: int(b)
):<> [r:nat | r < b] int(r) = "mac#atspre_g0int_nmod_int32"
(* Signed quotient and remainder (C truncation): the divisor is nonzero and
   MIN / -1 is excluded by the type; no silent 0 for a zero divisor. *)
fun arith_div{a,b:int | DIV_FITS(a,b)}(a: int(a), b: int(b)):<> I32 = "mac#atspre_g0int_div_int32"
fun arith_mod{a,b:int | DIV_FITS(a,b)}(a: int(a), b: int(b)):<> I32 = "mac#atspre_g0int_mod_int32"

(* Proven 64-bit arithmetic for document coordinates (foundation/doc_pixel.sats): the type is the
   no-overflow proof, so each operation is the prelude's unchecked int64 instruction (no
   checked_int.cats routing, no new C). An llint is a C long long and atstype_int64 is int64_t: the
   lowering trusts that both are the same 64-bit two's-complement range (tools/lint/tcb.toml,
   c_long_long_is_64_bits), so an llint passes to and from these instructions unchanged. The
   widening of an int is the prelude's own g1int2int_int_llint (doc_pixel.dats). *)
(* The narrowing of an llint the caller has proven to lie within I32_MIN..I32_MAX: the same value
   as an int (airlock.cats, anth_int_of_llint). *)
fun int_of_llint{v:int | I32_MIN <= v; v <= I32_MAX}(
    v: llint(v)
):<> int(v) = "mac#anth_int_of_llint"
(* The widening of any int, indexed or not: the identity macro (no new C), whose int result C
   converts to the long long it is stored in or passed as, the value unchanged. Its range is the
   assumption c_int_is_32_bits (tools/lint/tcb.toml): every dynamic int value is a 32-bit int. *)
fun llint_of_any_int(
    v: int
):<> [r:int | I32_MIN <= r; r <= I32_MAX] llint(r) = "mac#anth_airlock_int"
fun llint_add{a,b:int | ADD64_FITS(a,b)}(
    a: llint(a),
    b: llint(b)
):<> llint(a + b) = "mac#atspre_g0int_add_int64"
fun llint_sub{a,b:int | SUB64_FITS(a,b)}(
    a: llint(a),
    b: llint(b)
):<> llint(a - b) = "mac#atspre_g0int_sub_int64"
fun llint_mul{a,b:int | MUL64_FITS(a,b)}(
    a: llint(a),
    b: llint(b)
):<> llint(a * b) = "mac#atspre_g0int_mul_int64"
fun llint_ndiv{a,b:int | a >= 0; b > 0}(
    a: llint(a),
    b: llint(b)
):<> llint(ndiv(a, b)) = "mac#atspre_g0int_div_int64"
fun llint_nmod{a,b:int | a >= 0; b > 0}(
    a: llint(a),
    b: llint(b)
):<> [r:nat | r < b] llint(r) = "mac#atspre_g0int_nmod_int64"
