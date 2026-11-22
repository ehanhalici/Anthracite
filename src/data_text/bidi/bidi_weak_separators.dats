#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_sequence.sats"
staload "data_text/bidi/bidi_predicates.sats"
staload "data_text/bidi/bidi_weak.sats"

fun adjacent {s:nat}{w:nat}(work: !BidiWorkOf(w), seq: !BidiSequenceOf(s), i: int): BidiClass =
  if ilt(i,0) then bidi_sequence_sos(seq)
  else if ige(i,bidi_sequence_count(seq)) then bidi_sequence_eos(seq)
  else bidi_sequence_class(work,seq,i)

fun separator_type(kind: BidiClass, left: BidiClass, right: BidiClass): BidiClass =
  if not(bidi_is_separator(kind)) then kind
  else if bidi_is_en(left) andalso bidi_is_en(right) then BEN()
  else if bidi_is_cs(kind) andalso bidi_is_an(left) andalso bidi_is_an(right) then BAN()
  else kind

fun separators {s:nat}{w:nat}{n:nat} .<n>. (n: int(n), work: !BidiWorkOf(w), seq: !BidiSequenceOf(s), i: int): void =
  if n = 0 then () else let
    val kind = bidi_sequence_class(work,seq,i)
    val next = separator_type(kind,adjacent(work,seq,isub(i,1)),adjacent(work,seq,iadd(i,1)))
    val () = bidi_sequence_set(work,seq,i,next)
  in separators(n-1,work,seq,iadd(i,1)) end

fun terminator_end {s:nat}{w:nat}{c,i:nat | i <= c} .<c-i>. (
  c: int(c), work: !BidiWorkOf(w), seq: !BidiSequenceOf(s), i: int(i)): [j:int | i <= j; j <= c] int(j) =
  if i >= c then i
  else if not(bidi_is_et(bidi_sequence_class(work,seq,i))) then i
  else terminator_end(c,work,seq,i+1)

(* start is a terminator: the group ends strictly after it. *)
fun resolve_group {s:nat}{w:nat}{c,i:nat | i < c} (
  c: int(c), work: !BidiWorkOf(w), seq: !BidiSequenceOf(s), start: int(i)): [j:int | i < j; j <= c] int(j) = let
  val finish = terminator_end(c,work,seq,start+1)
  val joins = bidi_is_en(adjacent(work,seq,isub(start,1))) orelse bidi_is_en(adjacent(work,seq,finish))
  val () = if joins then bidi_sequence_fill(work,seq,start,finish,BEN()) else ()
in finish end

fun terminators {s:nat}{w:nat}{c,i:nat | i <= c} .<c-i>. (c: int(c), work: !BidiWorkOf(w), seq: !BidiSequenceOf(s), i: int(i)): void =
  if i >= c then ()
  else if bidi_is_et(bidi_sequence_class(work,seq,i)) then terminators(c,work,seq,resolve_group(c,work,seq,i))
  else terminators(c,work,seq,i+1)

fun remaining {s:nat}{w:nat}{n:nat} .<n>. (n: int(n), work: !BidiWorkOf(w), seq: !BidiSequenceOf(s), i: int): void =
  if n = 0 then () else let
    val kind = bidi_sequence_class(work,seq,i)
    val () = if bidi_is_separator(kind) orelse bidi_is_et(kind) then bidi_sequence_set(work,seq,i,BON()) else ()
  in remaining(n-1,work,seq,iadd(i,1)) end

implement bidi_weak_numbers(work,seq) = let
  val n = airlock_nat(bidi_sequence_count(seq))
  val () = separators(n,work,seq,0)
  val () = terminators(n,work,seq,0)
in remaining(n,work,seq,0) end
