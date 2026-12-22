staload "foundation/arith.sats"
staload "mem.sats"
staload "foundation/doc_pixel.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/opentype/position/gpos_value_types.sats"

fun glyph_position_ready(status: GlyphPositionStatus):<> bool
(* A 64-bit coordinate inside the int range is ready, one past either end is an overflow. *)
fun glyph_position_checked{v:int | I64_MIN <= v; v <= I64_MAX}(value: llint(v)):<1> GlyphCoordinate
(* first + second, first - second and -first of two ints, exact in 64 bits, then checked. *)
fun glyph_position_sum(first: int, second: int):<1> GlyphCoordinate
fun glyph_position_difference(first: int, second: int):<1> GlyphCoordinate
fun glyph_position_negated(first: int):<1> GlyphCoordinate
fun glyph_position_change(
    xa: GlyphCoordinate,
    ya: GlyphCoordinate,
    xo: GlyphCoordinate,
    yo: GlyphCoordinate,
    old: GlyphPosition
):<> GlyphPositionChange
fun glyph_position_value{nb:nat}(
    b: !BufN(nb),
    scale: GlyphScaleIn,
    value: OtValueInfo,
    old: GlyphPosition
):<1> GlyphPositionChange
fun glyph_position_cache_make{n:nat | n <= SZ_MAX}(count: int(n)):<1> GlyphPositionCache(n)
fun glyph_position_cache_get{n:nat}(
    cache: !GlyphPositionCache(n),
    index: GlyphNode(n)
):<> GlyphPosition
fun glyph_position_cache_set{n:nat}(
    cache: !GlyphPositionCache(n),
    index: GlyphNode(n),
    value: GlyphPosition
):<!wrt> void
fun glyph_position_cache_dispose{n:nat}(cache: GlyphPositionCache(n)):<1> void
(* The cache column mirrors the storage column row for row (same n); copy/commit move every row. *)
fun glyph_position_cache_copy{n:nat}(
    storage: !GlyphStorage(n),
    cache: !GlyphPositionCache(n)
):<!wrt> void
fun glyph_position_cache_commit{n:nat}(
    cache: !GlyphPositionCache(n),
    storage: !GlyphStorage(n)
):<!wrt> void
fun glyph_position_nominal_bytes{nb:nat}{n:nat}(
    b: !BufN(nb),
    info: SfntInfo,
    scale: GlyphScaleIn,
    storage: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    cache: !GlyphPositionCache(n)
):<1> GlyphPositionStatus
