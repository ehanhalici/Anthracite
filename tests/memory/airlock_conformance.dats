#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "airlock.sats"
staload "os/process.sats"

staload "os/cstr.sats"

datatype BoundaryTest =
      ValidI32
    | OverflowNarrow
    | UnderflowNarrow
    | InvalidArguments

fun mode_of(): BoundaryTest =
    if ieq(argument_count(), 1) then
        ValidI32()
    else if ieq(argument_count(), 2) andalso ieq(c_strcmp(argument_at(1), "--narrow-overflow"), 0)
    then
        OverflowNarrow()
    else if ieq(argument_count(), 2) andalso ieq(c_strcmp(argument_at(1), "--narrow-underflow"), 0)
    then
        UnderflowNarrow()
    else
        InvalidArguments()

fun valid_i32(): int = let
    val maximum32 = airlock_i32(2147483647LL)
    and minimum32 = airlock_i32(~2147483648LL)
    val ok = ieq(maximum32, SIGNED_INT_MAX_VALUE) andalso ieq(minimum32, ~SIGNED_INT_MAX_VALUE - 1)
in
    if ok then 0 else 1
end

implement main0() =
    case+ mode_of() of
    | InvalidArguments() => exit(2)
    | ValidI32() => if igt(valid_i32(), 0) then exit(1) else ()
    | OverflowNarrow() => exit(airlock_i32(2147483648LL))
    | UnderflowNarrow() => exit(airlock_i32(~2147483649LL))
