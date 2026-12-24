(* The times of Windows and those of the program. Windows counts the ticks of 100 ns since the start of 1601, the
   program the seconds since the start of 1970 and the nanoseconds past them. Pure: no call is made. *)
staload "foundation/doc_pixel.sats"
staload "effect/need.sats"

(* A time as Windows counts it; 0 is none (a file system that keeps no such time says so). *)
typedef Ticks = [t:nat | t <= I64_MAX] llint(t)
(* The 32 bits of a word, whatever they mean to the call. *)
typedef Word = [w:nat | w <= 4294967295] llint(w)

fun word_of(word: uint):<> Word
(* The two words of a time or a size; one with the top bit set is none, and reads as 0. *)
fun ticks_of_words(high: Word, low: Word):<> Ticks
fun high_word(ticks: Ticks):<> uint
fun low_word(ticks: Ticks):<> uint

(* A time before 1970 has seconds below 0, and its nanoseconds count up from them all the same. *)
typedef TickSeconds = [s:int | ~11644473600 <= s; s <= 910692730086] llint(s)

fun tick_seconds(ticks: Ticks):<> TickSeconds
fun tick_part(ticks: Ticks):<> SubSecond
(* The ticks at that time, a part of a tick left out; ~1 for a time Windows cannot count (before 1601 or past
   the year 30827), and for the very first tick, which stands for no time. *)
fun ticks_at(seconds: llint, nanoseconds: SubSecond):<> [t:int | ~1 <= t; t <= I64_MAX] llint(t)
