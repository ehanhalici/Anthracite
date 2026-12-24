(* How the lock file names its holder, on every system alike: the process number in decimal and a newline. *)
staload "foundation/arith.sats"

(* Room for the ten digits of the greatest int and the newline. *)
stadef PID_DIGITS = 10
stadef PID_LINE_BYTES = 11

macdef PID_DIGITS = 10
macdef PID_LINE_BYTES = 11

(* The line of pid, at the end of line: it starts at the index answered and ends with the array. *)
fun pid_line_put{l:addr}{p:nat}(
    at: !array_v(byte, l, PID_LINE_BYTES) | line: ptr(l),
    pid: int(p)
):<!wrt> [i:nat | i < PID_DIGITS] int(i)
(* The number the first n bytes start with; 0 when they start with none, or with one that is no int. *)
fun pid_named{l:addr}{c,n:nat | n <= c; n <= SZ_MAX}(
    at: !array_v(byte, l, c) | text: ptr(l),
    n: int(n)
):<> Nat
