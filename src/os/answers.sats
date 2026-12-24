(* The gates of what a system call answers, for the backends of the operating system and the window
   alone: each int is read once where it is answered (foundation/checked_ix.hats int_word) and one gate
   states what it may be. *)
staload "effect/need.sats"

(* The one log line of a broken answer: the value v that site read outside its range lo .. hi. *)
fun int_range_rejected{lo,hi:int}{v:int | v < lo || v > hi}(site: string, v: int(v)):<1> void
(* A status word (0 or 1): a word outside 0 .. 1 is logged under the call's name and read as the near
   end, never silently. *)
fun answered_flag{v:int}(
    site: string,
    word: int(v)
):<1> [r:nat | r <= 1; r == v || (v < 0 && r == 0) || (v > 1 && r == 1)] int(r)
(* A size, a descriptor or a count: every negative word is the call's failure, ~1. *)
fun count_or_none{v:int}(v: int(v)):<> [r:int | (v >= 0 && r == v) || (v < 0 && r == ~1)] int(r)
(* The end of a system call that answers 0 when it took effect: why it did not is not known here
   (errno is not read), so a failure is IngressIoFailed. *)
fun zero_is_done{v:int}(status: int(v)):<> EffectEnd(v == 0)
(* The same for a boundary function that answers 1 when it took effect. *)
fun one_is_done{r:nat | r <= 1}(status: int(r)):<> EffectEnd(r == 1)
(* The system states the nanoseconds of a file time below one second; a word outside that is a broken
   producer: logged and read as the near end, as answered_flag does. *)
fun sub_second{v:int}(v: int(v)):<1> SubSecond
