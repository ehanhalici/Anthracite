staload "mem.sats"
staload "data_font/native/ownership/font_native_types.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_font/native/text/native_text_items_types.sats"

vtypedef FontSpanSlot = Option_vt(FontNativeRun)

(* n run slots: a slot below n is a proven index. *)
datavtype FontSpanRunsOf(n:int) =
    {n:nat}{l:addr} FontSpanRuns(n) of (array_v(FontSpanSlot, l, n), mfree_gc_v(l) | ptr(l), int(n))

vtypedef FontSpanRuns = [n:nat] FontSpanRunsOf(n)

(* SpanSkipPart keeps an unsupported-script or shaping-rejected item's source
   range with zero ink and zero advance, so the rest of the row still draws. *)
datatype FontSpanPartKind =
      SpanTextPart
    | SpanTabPart
    | SpanLineEndPart
    | SpanSkipPart

typedef FontSpanPart = @{
    kind = FontSpanPartKind,
    start = int,
    finish = int,
    sourceStart = int,
    sourceEnd = int,
    level = int,
    width = int,
    x = int
}

(* The visual order table holds the n part indices in 4*n <= c bytes, so every walk over the n parts reads proven words. *)
datavtype FontSpanLayoutOf(n:int) =
    {n,c:nat | 4 * n <= c} FontSpanLayout(n) of (
        NativeTextAnalysis,
        NativeTextItemsOf(n),
        FontSpanRunsOf(n),
        arrayptr(FontSpanPart, n),
        BufN(c),
        int(n),
        int,
        int
    )

vtypedef FontSpanLayout = [n:nat] FontSpanLayoutOf(n)

(* SpanMissing and SpanUnsupported are presentation failures: the row installs
   a zero-ink skip part and stays accepted. The remaining variants are
   infrastructure errors and keep the whole span rejected. *)
datatype FontSpanFailure =
      SpanAnalysis
    | SpanItems
    | SpanContext
    | SpanShaping
    | SpanCapacity
    | SpanOverflow
    | SpanParagraph
    | SpanMissing
    | SpanUnsupported

datavtype FontSpanRead =
      FontSpanAccepted of FontSpanLayout
    | FontSpanRejected of FontSpanFailure

(* Wrap tables of a source of n bytes: the break flag table holds the n+1 byte
   positions 0..n and the prefix advance table (26.6 units) the n+1 words 0..n,
   both addressed by capacity (a C scanner fills them; the logical length stays
   0). The capacities c and d are static facts, so every read of a position
   p <= n is proven. *)
datavtype WrapTablesOf(n:int) =
    {n,c,d:nat | n + 1 <= c; 4 * n + 4 <= d} WrapTables(n) of (BufN(c), BufN(d))

(* Refused: the source is longer than the tables can address (or negative); the
   caller lays the text out without a break table. *)
datavtype WrapMetrics =
      {n:nat} WrapMetricsReady of (int(n), WrapTablesOf(n))
    | WrapMetricsRefused of ()

macdef WRAP_PREFIX_MAX_SOURCE_BYTES = 536870910
