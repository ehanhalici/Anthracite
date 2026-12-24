(* Where the lines of the log go: the error stream of the process, one thread at a time. For the log line alone
   (os/base/log_line.dats); implemented by the backend of the operating system, in the part linked into every
   program. Nothing here allocates. *)

(* This thread writes and no other does: only taking the stream gives this, and giving it back uses it up. *)
absview LogHeld

fun log_out_take():<!wrt>(LogHeld | void)
fun log_out_give(held: LogHeld | ):<!wrt> void

(* Whether a person reads it on a terminal, which shows colours. *)
fun log_out_is_terminal(held: !LogHeld | ):<!wrt> bool
(* How many of the count bytes at start were written, 0 or less when none could be; start is in the n bytes at
   l, and so is all it writes. *)
fun log_out_write{l:addr}{n,o,k:nat | o + k <= n}(
    held: !LogHeld, bytes: !array_v(char, l, n) | start: ptr(l + o * sizeof(char)),
    count: int(k)
):<!wrt> [r:int | r <= k] int(r)
