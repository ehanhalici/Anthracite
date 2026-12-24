(* The numbers of Windows as the program counts: for the *_win.dats of this directory. Pure: no call is made. *)
staload "foundation/doc_pixel.sats"

(* The greatest number told by whole_number. *)
stadef WHOLE_MAX = 4611686018427387904

(* A count of 64 bits, held at 2^62. *)
fun whole_number(v: ullint):<> [n:nat | n <= WHOLE_MAX] llint(n)
(* A count of 32 bits. *)
fun word_number(v: uint):<> [n:nat | n <= 4294967295] llint(n)

typedef AnyLong = [v:int | I64_MIN <= v; v <= I64_MAX] llint(v)
typedef TimeSpan = [v:nat | v <= I64_MAX] llint(v)

(* How many nanoseconds ticks of a clock are that ticks per_second times a second: exact but for the part of a nanosecond, and no
   step of it is too great for 64 bits. 0 for a clock that does not go or counts below 0; held at 292 years. One of more than 2^33 ticks a second, which none is,
   tells whole seconds. *)
fun ticks_as_nanoseconds(ticks: AnyLong, per_second: AnyLong):<> TimeSpan
