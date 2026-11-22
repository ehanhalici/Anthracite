#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_sequence.sats"
staload "data_text/bidi/bidi_predicates.sats"
staload "data_text/bidi/bidi_resolution.sats"

fun neutral_end {s:nat}{w:nat}{c,i:nat | i <= c} .<c-i>. (
  c: int(c), work: !BidiWorkOf(w), seq: !BidiSequenceOf(s), i: int(i)): [j:int | i <= j; j <= c] int(j) =
  if i >= c then i
  else if not(bidi_is_neutral(bidi_sequence_class(work,seq,i))) then i
  else neutral_end(c,work,seq,i+1)

(* start is neutral: the group ends strictly after it. *)
fun resolve_group {s:nat}{w:nat}{c,i:nat | i < c} (
  c: int(c), work: !BidiWorkOf(w), seq: !BidiSequenceOf(s), start: int(i), left: BidiClass
): [j:int | i < j; j <= c] int(j) = let
  val finish = neutral_end(c,work,seq,start+1)
  val after = if ieq(finish,bidi_sequence_count(seq)) then bidi_sequence_eos(seq)
    else bidi_sequence_class(work,seq,finish)
  val right = bidi_numeric_direction(after)
  val direction = if bidi_class_is_ltr(left) = bidi_class_is_ltr(right) then left
    else bidi_level_direction(bidi_sequence_level(seq))
  val () = bidi_sequence_fill(work,seq,start,finish,direction)
in finish end

fun resolve {s:nat}{w:nat}{c,i:nat | i <= c} .<c-i>. (
  c: int(c), work: !BidiWorkOf(w), seq: !BidiSequenceOf(s), i: int(i), left: BidiClass): void =
  if i >= c then ()
  else if bidi_is_neutral(bidi_sequence_class(work,seq,i)) then let
    val next = resolve_group(c,work,seq,i,left)
  in resolve(c,work,seq,next,bidi_numeric_direction(bidi_sequence_class(work,seq,isub(next,1)))) end
  else resolve(c,work,seq,i+1,bidi_numeric_direction(bidi_sequence_class(work,seq,i)))

implement bidi_resolve_neutrals(work,seq) =
  resolve(airlock_nat(bidi_sequence_count(seq)),work,seq,0,bidi_sequence_sos(seq))
