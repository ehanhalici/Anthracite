staload "mem.sats"
staload "flag.sats"
staload "foundation/arith.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/face_id.sats"
staload "data_font/text/span/font_span_types.sats"

(* One recorded width of the table: the key's bytes are length bytes of the arena at offset, inside
   its a bytes by the type, so a row that is read needs no check. A vacant row (taken false) keeps
   nothing: an empty key at 0. *)
typedef MetricRow(a:int) = [o,n:nat | o + n <= a] @{
    taken = bool,
    offset = int(o),
    length = int(n),
    px = FontPx,
    primaryGeneration = Nat,
    fallbackGeneration = Nat,
    primary = FaceIdRead,
    fallback = FaceIdRead,
    value = [v:nat | v <= SPAN_PX_MAX] int(v),
    symbol = FaceIdRead,
    symbolGeneration = Nat,
    emoji = FaceIdRead,
    emojiGeneration = Nat
}

(* The table holds 4*b rows for b buckets; the arena holds a bytes of keys. Both capacities are
   static indices, so a slot below 4*b and an arena range inside a are proven by the type checker.
   The main session uses 8192 buckets and a 2 MiB arena; a worker session a small table (it measures
   the rows of the lines it wraps, not the whole document). *)
(* The last field: a miss is traced (event=metric_miss) when On, as the shell read
   ANTHRACITE_TRACE_METRIC_MISSES when it enabled the session. *)
(* The fifth field is the arena write cursor: the next record's key bytes start there, so it lies
   inside the arena (cursor <= a). The arena is a size (SZ_MAX), so an arena offset plus a key length
   is a sum of sizes. *)
datavtype FontTextMetrics =
    {b,a:pos | 4 * b <= SZ_MAX; a <= SZ_MAX}{l:addr} FontTextMetrics of (
        arrayptr(MetricRow(a), l, 4 * b),
        BufN(a),
        int(b),
        int(a),
        natLte(a),
        Toggle
    )

(* bucket is the hash reduced modulo 8192; a table of b buckets reads bucket mod b, whose four ways are
   the slots 4*(bucket mod b) .. 4*(bucket mod b)+3. *)
typedef FontTextMetricKey = @{
    length = Sz,
    px = FontPx,
    primary = FaceIdRead,
    fallback = FaceIdRead,
    symbol = FaceIdRead,
    emoji = FaceIdRead,
    primaryGeneration = Nat,
    fallbackGeneration = Nat,
    symbolGeneration = Nat,
    emojiGeneration = Nat,
    bucket = natLt(8192)
}

fun font_text_metrics_make(trace: Toggle):<1> FontTextMetrics
(* 1024 buckets (4096 rows) and a 256 KiB arena: the worker sessions' table. *)
fun font_text_metrics_make_small(trace: Toggle):<1> FontTextMetrics
fun font_text_metrics_dispose(m: FontTextMetrics):<1> void

(* A lookup answers in a flat record (no box per query): @{found=true,value=v} or @{found=false,value=0}.
   The flag is the index: a miss carries the value 0. A recorded value is a pixel width by its type. *)
typedef FontTextMetricRead = [f:bool][v:nat | v <= SPAN_PX_MAX; f || v == 0] @{
    found = bool(f),
    value = int(v)
}

(* A length past buf_len(b) is a miss. *)
fun font_text_metrics_lookup{n:nat}(
    m: !FontTextMetrics,
    f: !Font,
    b: !Buf,
    n: int(n),
    px: FontPx
):<1> FontTextMetricRead
(* The measured width of the engine, a pixel width by its type; a length past buf_len(b) is not
   recorded. *)
fun font_text_metrics_insert_width{n:nat}(
    m: &FontTextMetrics >> FontTextMetrics,
    f: !Font,
    b: !Buf,
    n: int(n),
    px: FontPx,
    value: [v:nat | v <= SPAN_PX_MAX] int(v)
):<1> void
fun font_text_metric_key{n:nat | n <= SZ_MAX}(
    f: !Font,
    b: !Buf,
    n: int(n),
    px: FontPx
):<1> FontTextMetricKey
(* Whether the row at slot records the key whose bytes begin b. *)
fun font_text_metric_matches{b,a:pos | 4 * b <= SZ_MAX; a <= SZ_MAX}{l:addr}(
    table: !arrayptr(MetricRow(a), l, 4 * b),
    arena: !BufN(a),
    b: !Buf,
    key: FontTextMetricKey,
    slot: natLt(4 * b)
):<1> bool
