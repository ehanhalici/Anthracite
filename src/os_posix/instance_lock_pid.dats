#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "os_posix/instance_lock_pid.sats"

macdef CHAR_ZERO = 48
macdef CHAR_NEWLINE = 10

(* The last i digits of n, right to left, zeros in front. *)
fun digits_put{l:addr}{n:nat}{i:nat | i <= PID_DIGITS} .<i>. (
    at: !array_v(byte, l, PID_LINE_BYTES) | line: ptr(l),
    n: int(n),
    i: int(i)
):<!wrt> void =
    if i > 0 then let
        val () = !line.[i - 1] := byte_of_int(CHAR_ZERO + n % 10)
    in
        digits_put(at | line, n / 10, i - 1)
    end

(* The first digit from i on that is no leading zero; the last one is a digit whatever it is. *)
fun digits_start{l:addr}{i:nat | i < PID_DIGITS} .<PID_DIGITS-i>. (
    at: !array_v(byte, l, PID_LINE_BYTES) | line: ptr(l),
    i: int(i)
):<> [k:nat | k < PID_DIGITS] int(k) =
    if i + 1 < PID_DIGITS then
        if byte_nat(!line.[i]) = CHAR_ZERO then
            digits_start(at | line, i + 1)
        else
            i
    else
        i

implement pid_line_put(at | line, pid) = let
    val () = digits_put(at | line, pid, PID_DIGITS)
    val () = !line.[PID_DIGITS] := byte_of_int(CHAR_NEWLINE)
in
    digits_start(at | line, 0)
end

(* The greatest number another digit can follow, the sum an int all the same. *)
stadef PID_HEAD_MAX = 214748363

macdef PID_HEAD_MAX = 214748363

(* named: the number of the digits before i. *)
fun digits_read{l:addr}{c,n:nat | n <= c; n <= SZ_MAX}{i:nat | i <= n} .<n-i>. (
    at: !array_v(byte, l, c) | text: ptr(l),
    n: int(n),
    i: int(i),
    named: Nat
):<> Nat =
    if i < n then let
        val digit = byte_nat(!text.[i]) - CHAR_ZERO
    in
        if digit < 0 then
            named
        else if digit > 9 then
            named
        else if named <= PID_HEAD_MAX then
            digits_read(at | text, n, i + 1, named * 10 + digit)
        else
            0
    end else
        named

implement pid_named(at | text, n) = digits_read(at | text, n, 0, 0)
