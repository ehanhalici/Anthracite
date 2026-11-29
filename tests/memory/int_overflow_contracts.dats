#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "os/fs.sats"

staload "os/cstr.sats"

macdef TEST_INT_MAX = 2147483647
macdef TEST_INT_MIN = ~2147483647 - 1

(* Signed int overflow must stop the process (checked_int.cats). The mode is the
   argument count, so no operand is a compile-time constant:
   1 = in-range arithmetic (exit 0), 2 = add, 3 = mul, 4 = INT_MIN / -1. *)
fun overflow(mode: int): int =
    if ieq(mode, 2) then
        iadd(TEST_INT_MAX, mode)
    else if ieq(mode, 3) then
        imul(TEST_INT_MAX, mode)
    else
        idiv(TEST_INT_MIN, isub(3, mode))

implement main0() = let
    val mode = c_argc()
in
    if igt(mode, 1) then
        println!("event=int_overflow_contract status=not_stopped value=", overflow(mode))
    else let
        val ok =
            ieq(iadd(TEST_INT_MAX, isub(0, c_argc())), 2147483646)
                andalso ieq(idiv(TEST_INT_MIN, c_argc()), TEST_INT_MIN)
                andalso ieq(imul(TEST_INT_MIN, c_argc()), TEST_INT_MIN)
        val () = println!("event=int_overflow_contracts ok=", ok)
    in
        if ok then () else exit(1)
    end
end
