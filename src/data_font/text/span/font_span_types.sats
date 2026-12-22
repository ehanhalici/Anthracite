staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/native/ownership/font_native_types.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_font/native/text/native_text_items_types.sats"
staload "data_text/bidi/bidi_types.sats"

vtypedef FontSpanSlot = Option_vt(FontNativeRun)

(* n run slots: a slot below n is a proven index, and n is a size (n <= SZ_MAX), so a walk over the slots adds 1 to an
   index without overflow. *)
datavtype FontSpanRunsOf(n:int) =
    {n:nat | n <= SZ_MAX}{l:addr} FontSpanRuns(n) of (
        array_v(FontSpanSlot, l, n), mfree_gc_v(l) | ptr(l),
        int(n)
    )

vtypedef FontSpanRuns = [n:nat] FontSpanRunsOf(n)

(* SpanSkipPart keeps an unsupported-script or shaping-rejected item's source
   range with zero ink and zero advance, so the rest of the row still draws. *)
datatype FontSpanPartKind =
      SpanTextPart
    | SpanTabPart
    | SpanLineEndPart
    | SpanSkipPart

(* A text width in 26.6 units: the advance of a run or a part, and the total of a layout. The bound is 64 times
   the largest pixel width SPAN_PX_MAX (PX_MAX - 1, foundation/pixel.sats), so a width read in pixels is a
   screen coordinate. It is set once where the advances are summed (a run's advance where it becomes a part,
   the running total where the parts are filled): a wider run or line is rejected there (SpanOverflow). Two
   widths still add without overflow. *)
stadef SPAN_PX_MAX = 16777215
stadef SPAN_WIDTH_MAX = 1073741760
typedef FontSpanAdvance = [w:nat | w <= SPAN_WIDTH_MAX] int(w)

macdef SPAN_WIDTH_MAX_VALUE = 1073741760

(* A part's scalar range comes from an item (NativeTextItem: naturals, start <= finish) or is empty. *)
typedef FontSpanPart = [s,f:nat | s <= f] @{
    kind = FontSpanPartKind,
    start = int(s),
    finish = int(f),
    sourceStart = Nat,
    sourceEnd = Nat,
    level = BidiLevel,
    width = FontSpanAdvance,
    x = FontSpanAdvance
}

(* The total advance of a layout is a width (the sum of its parts, bounded where they are filled) and the
   paragraph direction is 0 (left-to-right) or 1 (right-to-left): both are written once, by an accepted
   build. *)
typedef FontSpanWidth = FontSpanAdvance
typedef FontSpanDirectionOf = [d:int | d >= 0; d <= 1] int(d)

(* The visual order table is a typed column of n part indices, each below n where it is written, so a walk over the
   parts reads a part with no check; its bytes are a size (4*n <= SZ_MAX), so an index adds 1 without overflow. *)
datavtype FontSpanLayoutOf(n:int) =
    {n:nat | 4 * n <= SZ_MAX} FontSpanLayout(n) of (
        NativeTextAnalysis,
        NativeTextItemsOf(n),
        FontSpanRunsOf(n),
        arrayptr(FontSpanPart, n),
        arrayptr(natLt(n), n),
        int(n),
        FontSpanWidth,
        FontSpanDirectionOf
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

(* The tables of a source of k bytes. Refused: the source is longer than the tables can address (or negative); the
   caller lays the text out without a break table. *)
datavtype WrapMetrics(k:int) =
    | {n:nat} WrapMetricsReady(n) of (int(n), WrapTablesOf(n))
    | WrapMetricsRefused(k) of ()

macdef WRAP_PREFIX_MAX_SOURCE_BYTES = 536870910
