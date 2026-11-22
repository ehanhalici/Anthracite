staload "mem.sats"
staload "data_text/bidi/bidi_types.sats"

(* n active indices: the column holds 4*n bytes, checked once where it is
   allocated, so reading below n is proven. *)
datavtype BidiSequenceOf(n:int) = {c:nat | 4*n <= c}
  BidiSequence(n) of (BufN(c), int(n), BidiClass, BidiClass, int)
vtypedef BidiSequence = [n:nat] BidiSequenceOf(n)
(* Only the active logical indices of one isolating run sequence. *)
fun bidi_sequence_count{n:nat}(seq: !BidiSequenceOf(n)): int(n)
(* The scalar position stored at slot i < n; use bidi_sequence_ix to turn it
   into a proven position of the work (the one check, in bidi_work_ix). *)
fun bidi_sequence_index{n:nat}{i:nat | i < n}(seq: !BidiSequenceOf(n), i: int(i)): int
fun bidi_sequence_ix{w,n:nat}{i:nat | i < n}(work: !BidiWorkOf(w), seq: !BidiSequenceOf(n), i: int(i)): Ix(w)
fun bidi_sequence_sos{n:nat}(seq: !BidiSequenceOf(n)): BidiClass
fun bidi_sequence_eos{n:nat}(seq: !BidiSequenceOf(n)): BidiClass
fun bidi_sequence_level{n:nat}(seq: !BidiSequenceOf(n)): int
fun bidi_sequence_class{w,n:nat}{i:nat | i < n}(work: !BidiWorkOf(w), seq: !BidiSequenceOf(n), i: int(i)): BidiClass
fun bidi_sequence_set{w,n:nat}{i:nat | i < n}(work: !BidiWorkOf(w), seq: !BidiSequenceOf(n), i: int(i), kind: BidiClass): void
fun bidi_sequence_dispose(seq: BidiSequence): void
fun bidi_sequence_fill{w,n:nat}{a,b:nat | a <= b; b <= n}(
  work: !BidiWorkOf(w), seq: !BidiSequenceOf(n), start: int(a), finish: int(b), kind: BidiClass): void
