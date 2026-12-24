(* The running program as the system sees it. Implemented by the backend of the operating system, in the
   part linked into every program with the runtime kernel (its base directory): nothing here needs the
   rest of the program. *)
staload "foundation/doc_pixel.sats"

(* The words of the command line, the program's own name first; an empty string for a number that is none of them.
   A path in a word or in a variable is written as the program writes one (os/files.sats). *)
fun argument_count():<!ref> Nat
fun argument_at{i:int}(i: int(i)):<!ref> string
(* The value of an environment variable: none when it is not set, which an empty one is not. *)
fun environment_value(name: string):<!ref> Stropt0
(* The monotonic clock in nanoseconds. *)
fun mono_ns():<!ref> [v:nat | v <= I64_MAX] llint(v)
(* 0, or ~1 when the wait was cut short. *)
fun pause_microseconds(us: Nat):<!wrt> [r:int | ~1 <= r; r <= 0] int(r)
(* The resident memory in KiB (0 when the system does not report it), ~1 for a negative report. *)
fun resident_kb():<!ref> [r:int | r >= ~1] int(r)
