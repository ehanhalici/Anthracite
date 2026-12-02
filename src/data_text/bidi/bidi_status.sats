staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/bidi/bidi_types.sats"

datatype BidiOverride =
      OverrideNone
    | OverrideLeft
    | OverrideRight

datatype BidiEntry =
      EmbeddingEntry
    | IsolateEntry

datatype EmbeddingDirection =
      EmbedLeft
    | EmbedRight

(* The counters of X1-X8 before scalar i: each one grows by at most one per scalar, so each is at
   most i (and i is below the paragraph size, so one more still fits). *)
typedef EmbeddingCountsOf(i:int) = [a,b,c:nat | a <= i; b <= i; c <= i] @{
    overflow_isolates = int(a),
    overflow_embeddings = int(b),
    valid_isolates = int(c)
}

(* The directional status stack: the base entry at depth 1 and one linked
   entry per push, the depth d a static index. The base entry always exists,
   so reading the top is total and no pop can cross it (pops stop at depth 1),
   and no stored code is ever decoded: every entry holds its datatypes. *)
datavtype BidiStackOf(d:int) =
    | StackBase(1) of (BidiDepth)
    | {k:pos} StackEntry(k + 1) of (BidiDepth, BidiOverride, BidiEntry, BidiStackOf(k))

vtypedef BidiStatus = [d:pos] BidiStackOf(d)

macdef BIDI_MAX_DEPTH = 125

fun bidi_status_make(base: BidiBase):<> BidiStatus
fun bidi_status_dispose(status: BidiStatus):<> void
fun bidi_status_level(status: !BidiStatus):<> BidiDepth
fun bidi_status_override(status: !BidiStatus):<> BidiOverride
fun bidi_status_isolate(status: !BidiStatus):<> bool
fun bidi_status_push(
    status: &BidiStatus >> _,
    level: BidiDepth,
    override: BidiOverride,
    entry: BidiEntry
):<!wrt> void
(* X7: removes the top entry when it is not the base and not an isolate entry. *)
fun bidi_status_pop_embedding(status: &BidiStatus >> _):<!wrt> void
(* X6a: removes entries down to and including the nearest isolate entry; the
   base entry is never removed. *)
fun bidi_status_pop_isolate(status: &BidiStatus >> _):<!wrt> void
(* The next odd or even level above the top entry: at most 127, so only a result of at most 125 can be pushed. *)
fun bidi_new_level(status: !BidiStatus, direction: EmbeddingDirection):<> [l:nat | l <= 127] int(l)
fun bidi_override_class(status: !BidiStatus, original: BidiClass):<> BidiClass
fun bidi_push_embedding{i:nat | i < SZ_MAX}(
    status: &BidiStatus >> _,
    counts: EmbeddingCountsOf(i),
    dir: EmbeddingDirection,
    override: BidiOverride
):<!wrt> EmbeddingCountsOf(i + 1)
fun bidi_push_isolate{i:nat | i < SZ_MAX}(
    status: &BidiStatus >> _,
    counts: EmbeddingCountsOf(i),
    dir: EmbeddingDirection
):<!wrt> EmbeddingCountsOf(i + 1)
fun bidi_pop_isolate{i:nat | i < SZ_MAX}(
    status: &BidiStatus >> _,
    counts: EmbeddingCountsOf(i)
):<!wrt> EmbeddingCountsOf(i + 1)
fun bidi_pop_embedding{i:nat | i < SZ_MAX}(
    status: &BidiStatus >> _,
    counts: EmbeddingCountsOf(i)
):<!wrt> EmbeddingCountsOf(i + 1)
fun bidi_explicit_levels{w:nat}(work: !BidiWorkOf(w), base: BidiBase): void
