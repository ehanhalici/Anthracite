staload "mem.sats"
staload "data_text/bidi/bidi_types.sats"

(* n active indices: the column holds 4*n bytes, checked once where it is
   allocated, so reading below n is proven. *)
datavtype BidiSequenceOf(n:int) = {c:nat | 4*n <= c}
  BidiSequence(n) of (BufN(c), int(n), BidiClass, BidiClass, int)
vtypedef BidiSequence = [n:nat] BidiSequenceOf(n)
(* Only the active logical indices of one isolating run sequence. *)
fun bidi_sequence_count{n:nat}(seq: !BidiSequenceOf(n)): int
fun bidi_sequence_index{n:nat}(seq: !BidiSequenceOf(n), i: int): int
fun bidi_sequence_sos{n:nat}(seq: !BidiSequenceOf(n)): BidiClass
fun bidi_sequence_eos{n:nat}(seq: !BidiSequenceOf(n)): BidiClass
fun bidi_sequence_level{n:nat}(seq: !BidiSequenceOf(n)): int
fun bidi_sequence_class(work: !BidiWork, seq: !BidiSequence, i: int): BidiClass
fun bidi_sequence_set(work: !BidiWork, seq: !BidiSequence, i: int, kind: BidiClass): void
fun bidi_sequence_dispose(seq: BidiSequence): void
fun bidi_sequence_fill(work: !BidiWork, seq: !BidiSequence, start: int, finish: int, kind: BidiClass): void
