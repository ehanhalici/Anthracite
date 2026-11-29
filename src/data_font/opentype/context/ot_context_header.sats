staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"

datavtype OtContextHeaderRead(m:int) =
      ContextHeaderAccepted(m) of OtContextInfoOf(m)
    | ContextHeaderRejected(m) of OtError

fun ot_context_info{m,o,l:nat | o + l <= m}(
    image: int(m),
    span: OtSpanAt(o, l),
    mode: OtContextMode,
    encoding: OtContextEncoding,
    header: int,
    count: int,
    floor: int,
    glyphs: int,
    lookups: int,
    pattern: OtContextPattern
): OtContextInfoOf(m)
fun ot_context_empty_pattern(span: OtSpan): OtContextPattern
fun ot_context_header_parse{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    glyphs: int,
    lookups: int,
    mode: OtContextMode
): OtContextHeaderRead(n)
(* sp is the info's span bound to the image; info is the descriptor being built. *)
fun ot_context_classes{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    info: &OtContextInfoOf(n)
): OtContextHeaderRead(n)
fun ot_context_direct{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    glyphs: int,
    lookups: int,
    mode: OtContextMode
): OtContextHeaderRead(n)
