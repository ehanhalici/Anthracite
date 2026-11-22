staload "mem.sats"
staload "data_text/bidi/bidi_types.sats"

datatype BidiOverride = OverrideNone | OverrideLeft | OverrideRight
datatype BidiEntry = EmbeddingEntry | IsolateEntry
datatype EmbeddingDirection = EmbedLeft | EmbedRight
typedef EmbeddingCounts = @{overflow_isolates=int,overflow_embeddings=int,valid_isolates=int}
(* The stack is three fixed-capacity columns; depth d (1 <= d <= 127) is the
   number of live entries, so every read at d-1 and write at d is proven. *)
stadef BIDI_STATUS_SLOTS = 127
datavtype BidiStatus = {d:int | 1 <= d; d <= BIDI_STATUS_SLOTS}
  BidiStatus of (BufN(BIDI_STATUS_SLOTS), BufN(BIDI_STATUS_SLOTS), BufN(BIDI_STATUS_SLOTS), int(d))

macdef BIDI_MAX_DEPTH = 125
macdef BIDI_STATUS_CAPACITY = 127
fun bidi_status_make(base: int): BidiStatus
fun bidi_status_dispose(status: BidiStatus): void
fun bidi_status_level(status: !BidiStatus): int
fun bidi_status_override(status: !BidiStatus): BidiOverride
fun bidi_status_isolate(status: !BidiStatus): bool
fun bidi_status_depth(status: !BidiStatus): int
fun bidi_status_push(status: !BidiStatus, level: int, override: BidiOverride, entry: BidiEntry): void
fun bidi_status_pop(status: !BidiStatus): void
fun bidi_new_level(status: !BidiStatus, direction: EmbeddingDirection): int
fun bidi_override_class(status: !BidiStatus, original: BidiClass): BidiClass
fun bidi_push_embedding(status: !BidiStatus, counts: EmbeddingCounts, dir: EmbeddingDirection, override: BidiOverride): EmbeddingCounts
fun bidi_push_isolate(status: !BidiStatus, counts: EmbeddingCounts, dir: EmbeddingDirection): EmbeddingCounts
fun bidi_pop_isolate(status: !BidiStatus, counts: EmbeddingCounts): EmbeddingCounts
fun bidi_pop_embedding(status: !BidiStatus, counts: EmbeddingCounts): EmbeddingCounts
fun bidi_explicit_levels{w:nat}(work: !BidiWorkOf(w), base: int): void
