staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"

datavtype OtContextHeaderRead(m:int) =
      ContextHeaderAccepted(m) of OtContextInfoOf(m)
    | ContextHeaderRejected(m) of OtError

fun ot_context_info{m:nat}(
    image: int(m),
    sets: OtContextSetsOf(m),
    mode: OtContextMode,
    encoding: OtContextEncoding,
    floor: Sz,
    glyphs: OtGlyphCount,
    lookups: natLte(65535),
    pattern: OtContextPatternOf(m)
):<> OtContextInfoOf(m)
fun ot_context_empty_pattern{m,o,l:nat | o + l <= m; o + l <= SZ_MAX}(
    span: OtSpanAt(o, l)
):<> OtContextPatternAt(m, 0)
fun ot_context_header_parse{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    glyphs: OtGlyphCount,
    lookups: natLte(65535),
    mode: OtContextMode
):<1> OtContextHeaderRead(n)
(* sp is the info's span bound to the image; info is the descriptor being built. *)
fun ot_context_classes{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    info: &OtContextInfoOf(n)
):<1> OtContextHeaderRead(n)
fun ot_context_direct{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    glyphs: OtGlyphCount,
    lookups: natLte(65535),
    mode: OtContextMode
):<1> OtContextHeaderRead(n)
