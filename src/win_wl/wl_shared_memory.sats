(* Memory that another program can be given: words of 32 bits, all 0 at first. *)
staload "foundation/arith.sats"
staload "os_posix/descriptor.sats"

(* The most words one piece has: the bytes of a size (SZ_MAX). *)
stadef SHARED_WORDS_MAX = 268435455

macdef SHARED_WORDS_MAX = 268435455

(* What gives the words at l back to the system: a linear proof, so that is done exactly once and nothing is
   read there after it. *)
absview MappingHeld(l:addr,w:int)

(* The words are mapped at l; whoever has the descriptor can map them too. *)
datavtype SharedOpening(w:int) =
    | {l:addr}{d:nat} SharedOpen(w) of (
          array_v(uint, l, w), MappingHeld(l, w), FdHeld(d) | ptr(l),
          int(d)
      )
    (* the system has no such memory to give *)
    | SharedNone(w) of ()

fun shared_memory_open{w:pos | w <= SHARED_WORDS_MAX}(words: int(w)):<1> SharedOpening(w)
fun shared_memory_close{l:addr}{w:pos | w <= SHARED_WORDS_MAX}(
    words: array_v(uint, l, w), held: MappingHeld(l, w) | at: ptr(l),
    w: int(w)
):<!wrt> void
