#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "os/process.sats"

(* The proven operations of foundation/arith_strict.hats at the edges of their
   range: the size class bound SZ_MAX = 2^30 - 1 and both int32 ends. Every
   operand is built from k = argc = 1, a run-time value, so nothing is folded at
   compile time; the build adds -fsanitize=undefined, so an operation that
   overflowed in C would stop the test. *)

(* The number of failed checks among n. *)
typedef Errors(n:int) = [e:nat | e <= n] int(e)

fun expect(name: string, got: int, want: int): Errors(1) =
    if got = want then
        0
    else let
        val () =
            println!("event=arith_contract status=failed case=", name, " got=", got, " want=", want)
    in
        1
    end

fun sums{k:int | k == 1}(k: int(k)): Errors(5) = let
    val sz = 1073741822 + k
    val top = 2147483646 + k
    val bottom = ~2147483647 - k
in
    expect("sz_plus_sz", sz + sz, 2147483646)
        + expect("max_minus_k_plus_k", (top - k) + k, 2147483647)
        + expect("min_plus_max", bottom + top, ~1)
        + expect("min_minus_min", bottom - bottom, 0)
        + expect("neg_max", ~top, ~2147483647)
end

fun products{k:int | k == 1}(k: int(k)): Errors(3) = let
    val sz = 1073741822 + k
    val side = 46339 + k
    val (pf | square) = arith_mul_bounded{46340,46340}(side, side)
    val (pf2 | edge) = arith_mul_bounded{46340,46340}(~side, side)
in
    expect("two_sz", 2 * sz, 2147483646)
        + expect("bounded_square", square, 2147395600)
        + expect("bounded_negative", edge, ~2147395600)
end

fun quotients{k:int | k == 1}(k: int(k)): Errors(6) = let
    val top = 2147483646 + k
    val bottom = ~2147483647 - k
in
    expect("max_ndiv_16", top / (15 + k), 134217727)
        + expect("max_nmod_16", top % (15 + k), 15)
        + expect("min_div_one", arith_div(bottom, k), ~2147483647 - 1)
        + expect("min_plus_one_div_minus_one", arith_div(bottom + k, ~k), 2147483647)
        + expect("negative_mod_truncates", arith_mod(~7 * k, 3), ~1)
        + expect("negative_div_truncates", arith_div(~7 * k, 2), ~3)
end

fun run{k:int | k == 1}(k: int(k)): Errors(14) = sums(k) + products(k) + quotients(k)

implement main0() = let
    val k = airlock_int(argument_count())
in
    if k = 1 then let
        val errors = run(k)
    in
        println!("event=arith_contracts errors=", errors)
    end else
        println!("event=arith_contracts status=failed reason=argc value=", k)
end
