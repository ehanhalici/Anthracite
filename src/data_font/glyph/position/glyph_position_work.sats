staload "mem.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/opentype/position/gpos_value_types.sats"

fun glyph_position_ready(status: GlyphPositionStatus): bool
(* Logs a visible rejection (a run whose live count is negative cannot be walked) and returns PositionReference. *)
fun glyph_position_live_log(event: string): void
fun glyph_position_checked(value: llint): GlyphCoordinate
fun glyph_position_sum(first: int, second: int): GlyphCoordinate
fun glyph_position_change(
    xa: GlyphCoordinate,
    ya: GlyphCoordinate,
    xo: GlyphCoordinate,
    yo: GlyphCoordinate,
    old: GlyphPosition
): GlyphPositionChange
fun glyph_position_value{nb:nat}(
    b: !BufN(nb),
    scale: GlyphScale,
    value: OtValueInfo,
    old: GlyphPosition
): GlyphPositionChange
fun glyph_position_cache_make{n:nat}(count: int(n)): GlyphPositionCache(n)
fun glyph_position_cache_get{n:nat}(
    cache: !GlyphPositionCache(n),
    index: GlyphNode(n)
): GlyphPosition
fun glyph_position_cache_set{n:nat}(
    cache: !GlyphPositionCache(n),
    index: GlyphNode(n),
    value: GlyphPosition
): void
fun glyph_position_cache_dispose{n:nat}(cache: GlyphPositionCache(n)): void
(* The cache column mirrors the storage column row for row (same n); copy/commit move every row. *)
fun glyph_position_cache_copy{n:nat}(storage: !GlyphStorage(n), cache: !GlyphPositionCache(n)): void
fun glyph_position_cache_commit{n:nat}(
    cache: !GlyphPositionCache(n),
    storage: !GlyphStorage(n)
): void
fun glyph_position_nominal{n:nat}(
    face: !SfntFace,
    scale: GlyphScale,
    storage: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    cache: !GlyphPositionCache(n)
): GlyphPositionStatus
fun glyph_position_nominal_bytes{nb:nat}{n:nat}(
    b: !BufN(nb),
    info: SfntInfo,
    scale: GlyphScale,
    storage: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    cache: !GlyphPositionCache(n)
): GlyphPositionStatus
