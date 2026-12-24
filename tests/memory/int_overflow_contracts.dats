#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "airlock.sats"
staload "os/process.sats"

(* The in-range side of int_overflow_abort: the operations whose overflowing forms are type
   errors there (int_overflow_reject_add / _mul / _div) are accepted at the edge where they still
   fit and compute exactly. k = argc = 1 is a run-time value, so nothing is folded at compile
   time; the build adds -fsanitize=undefined, so an operation that overflowed in C would stop the
   test. *)
fun edges{k:int | k == 1}(k: int(k)): bool = let
    val int_min = ~2147483647 - k
in
    (2147483647 + (0 - k) = 2147483646)
        andalso (arith_div(int_min, k) = int_min)
        andalso (int_min * 1 = int_min)
end

implement main0() = let
    val k = airlock_int(argument_count())
in
    if k = 1 then let
        val ok = edges(k)
        val () = println!("event=int_overflow_contracts ok=", ok)
    in
        if ok then () else exit(1)
    end else let
        val () = println!("event=int_overflow_contracts status=failed reason=argc value=", k)
    in
        exit(1)
    end
end
