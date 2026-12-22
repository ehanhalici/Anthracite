staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/bidi/bidi_types.sats"

(* n active positions of the work (w scalars): the column is typed, every entry
   is a position below w proven where the run sequence is built, so reading
   slot i < n needs no check. The column holds c >= n entries (c is kept for its release). The
   positions are distinct active scalars of the runs, so n is a size (n <= SZ_MAX). *)
datavtype BidiSequenceOf(n:int,w:int) =
    {c:nat | n <= c; n <= SZ_MAX} BidiSequence(n, w) of (
        arrayptr(Ix(w), c),
        int(c),
        int(n),
        BidiClass,
        BidiClass,
        BidiDepth
    )

vtypedef BidiSequence = [n,w:nat] BidiSequenceOf(n, w)

(* Only the active logical indices of one isolating run sequence. *)
fn bidi_sequence_count{w,n:nat}(seq: !BidiSequenceOf(n, w)):<> [n <= SZ_MAX] int(n)
(* The scalar position stored at slot i < n, already a position of the work. *)
fun bidi_sequence_index{w,n:nat}{i:nat | i < n}(seq: !BidiSequenceOf(n, w), i: int(i)):<> Ix(w)
fun bidi_sequence_sos{w,n:nat}(seq: !BidiSequenceOf(n, w)):<> BidiClass
fun bidi_sequence_eos{w,n:nat}(seq: !BidiSequenceOf(n, w)):<> BidiClass
fun bidi_sequence_level{w,n:nat}(seq: !BidiSequenceOf(n, w)):<> BidiDepth
fun bidi_sequence_class{w,n:nat}{i:nat | i < n}(
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(n, w),
    i: int(i)
):<> BidiClass
fun bidi_sequence_set{w,n:nat}{i:nat | i < n}(
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(n, w),
    i: int(i),
    kind: BidiClass
):<!wrt> void
fun bidi_sequence_dispose(seq: BidiSequence):<1> void
fun bidi_sequence_fill{w,n:nat}{a,b:nat | a <= b; b <= n}(
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(n, w),
    start: int(a),
    finish: int(b),
    kind: BidiClass
):<1> void
