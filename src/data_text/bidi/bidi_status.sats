staload "mem.sats"
staload "data_text/bidi/bidi_types.sats"

datatype BidiOverride = OverrideNone | OverrideLeft | OverrideRight
datatype BidiEntry = EmbeddingEntry | IsolateEntry
datatype EmbeddingDirection = EmbedLeft | EmbedRight
typedef EmbeddingCounts = @{overflow_isolates=int,overflow_embeddings=int,valid_isolates=int}
(* The directional status stack: the base entry at depth 1 and one linked
   entry per push, the depth d a static index. The base entry always exists,
   so reading the top is total and no pop can cross it (pops stop at depth 1),
   and no stored code is ever decoded: every entry holds its datatypes. *)
datavtype BidiStackOf(d:int) =
  | StackBase(1) of (int)
  | {k:pos} StackEntry(k+1) of (int, BidiOverride, BidiEntry, BidiStackOf(k))
vtypedef BidiStatus = [d:pos] BidiStackOf(d)

macdef BIDI_MAX_DEPTH = 125
fun bidi_status_make(base: int): BidiStatus
fun bidi_status_dispose(status: BidiStatus): void
fun bidi_status_level(status: !BidiStatus): int
fun bidi_status_override(status: !BidiStatus): BidiOverride
fun bidi_status_isolate(status: !BidiStatus): bool
fun bidi_status_push(status: &BidiStatus >> _, level: int, override: BidiOverride, entry: BidiEntry): void
(* X7: removes the top entry when it is not the base and not an isolate entry. *)
fun bidi_status_pop_embedding(status: &BidiStatus >> _): void
(* X6a: removes entries down to and including the nearest isolate entry; the
   base entry is never removed. *)
fun bidi_status_pop_isolate(status: &BidiStatus >> _): void
fun bidi_new_level(status: !BidiStatus, direction: EmbeddingDirection): int
fun bidi_override_class(status: !BidiStatus, original: BidiClass): BidiClass
fun bidi_push_embedding(status: &BidiStatus >> _, counts: EmbeddingCounts, dir: EmbeddingDirection, override: BidiOverride): EmbeddingCounts
fun bidi_push_isolate(status: &BidiStatus >> _, counts: EmbeddingCounts, dir: EmbeddingDirection): EmbeddingCounts
fun bidi_pop_isolate(status: &BidiStatus >> _, counts: EmbeddingCounts): EmbeddingCounts
fun bidi_pop_embedding(status: &BidiStatus >> _, counts: EmbeddingCounts): EmbeddingCounts
fun bidi_explicit_levels{w:nat}(work: !BidiWorkOf(w), base: int): void
