staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"

datatype OtContextAtom =
      LiteralGlyph
    | LiteralClass

fun ot_context_missing{kind:int}(domain: OtLayoutDomain(kind)): OtContextMatch(kind)
fun ot_context_result{kind:int}(
    domain: OtLayoutDomain(kind),
    pattern: OtContextPattern,
    rule: int
): OtContextMatch(kind)
(* The pattern is parsed once against the proven window (s < k, 4*k <= c): a pattern that does not
   fit it, or is not inside inputLimit, is a visible no-match (false). *)
fun ot_context_atoms_match{nb,c,k,s,m:nat | s < k; 4 * k <= c; m <= nb}(
    b: !BufN(nb),
    info: &OtContextInfoOf(m),
    p: OtContextPattern,
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int,
    atom: OtContextAtom
): bool
fun ot_context_direct_match{kind:int}{nb,m:nat | m <= nb}{n:pos}{c,k,s:nat | s < k; 4 * k <= c}(
    b: !BufN(nb),
    info: &OtContextInfoOf(m),
    domain: OtLayoutDomain(kind),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int
): OtContextMatch(kind)
fun ot_context_sets_match
    {kind:int}
    {nb,o,l,m:nat | o + l <= nb; m <= nb}
    {c,k,s:nat | s < k; 4 * k <= c}
(
    b: !BufN(nb),
    sp: OtSpanAt(o, l),
    info: &OtContextInfoOf(m),
    domain: OtLayoutDomain(kind),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int,
    index: int,
    atom: OtContextAtom
): OtContextMatch(kind)
