staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/span/font_span_types.sats"

(* The table holds 4*b slots of 13 words (52 bytes each): 208*b bytes for b buckets; the arena holds a
   bytes of keys. Both capacities are static indices, so a slot below 4*b and an arena range inside a
   are proven by the type checker. The main session uses 8192 buckets and a 2 MiB arena; a worker
   session a small table (it measures the rows of the lines it wraps, not the whole document). *)
(* The last field: a miss is traced (event=metric_miss), as the shell read
   ANTHRACITE_TRACE_METRIC_MISSES when it enabled the session. *)
(* The fifth field is the arena write cursor: the next record's key bytes start there, so it lies
   inside the arena (cursor <= a). The table and the arena are sizes (SZ_MAX), so a slot's word index
   13 * slot + field and an arena offset plus a key length are sums of sizes. *)
datavtype FontTextMetrics =
    {b,a:pos | 208 * b <= SZ_MAX; a <= SZ_MAX} FontTextMetrics of (
        BufN(208 * b),
        BufN(a),
        int(b),
        int(a),
        natLte(a),
        bool
    )

(* bucket is the hash reduced modulo 8192; a table of b buckets reads bucket mod b, whose four ways are
   the slots 4*(bucket mod b) .. 4*(bucket mod b)+3. *)
typedef FontTextMetricKey = @{
    length = Sz,
    px = int,
    primary = int,
    fallback = int,
    symbol = int,
    emoji = int,
    primaryGeneration = int,
    fallbackGeneration = int,
    symbolGeneration = int,
    emojiGeneration = int,
    bucket = natLt(8192)
}

fun font_text_metrics_make(trace: bool):<1> FontTextMetrics
(* 1024 buckets (208 KiB) and a 256 KiB arena: the worker sessions' table. *)
fun font_text_metrics_make_small(trace: bool):<1> FontTextMetrics
fun font_text_metrics_dispose(m: FontTextMetrics):<1> void

(* A lookup answers in a flat record (no box per query): @{found=true,value=v} or @{found=false,value=0}.
   The flag is the index: a miss carries the value 0. A recorded value is a pixel width: the table keeps it in
   the three low bytes of its word, so a read is below 2^24 by the type of a byte. *)
typedef FontTextMetricRead = [f:bool][v:nat | v <= SPAN_PX_MAX; f || v == 0] @{
    found = bool(f),
    value = int(v)
}

fun font_text_metrics_lookup(
    m: !FontTextMetrics,
    f: !Font,
    b: !Buf,
    n: int,
    px: int
):<1> FontTextMetricRead
(* A value from outside the text engine (a contract test): one that is not a pixel width is not recorded. *)
fun font_text_metrics_insert(
    m: &FontTextMetrics >> FontTextMetrics,
    f: !Font,
    b: !Buf,
    n: int,
    px: int,
    value: int
):<1> void
(* The measured width of the engine, a pixel width by its type. *)
fun font_text_metrics_insert_width(
    m: &FontTextMetrics >> FontTextMetrics,
    f: !Font,
    b: !Buf,
    n: int,
    px: int,
    value: [v:nat | v <= SPAN_PX_MAX] int(v)
):<1> void
fun font_text_metric_key{n:nat | n <= SZ_MAX}(
    f: !Font,
    b: !Buf,
    n: int(n),
    px: int
):<1> FontTextMetricKey
fun font_text_metric_matches{b,a:pos | 208 * b <= SZ_MAX; a <= SZ_MAX}(
    table: !BufN(208 * b),
    nb: int(b),
    arena: !BufN(a),
    na: int(a),
    b: !Buf,
    key: FontTextMetricKey,
    slot: natLt(4 * b)
):<1> bool
