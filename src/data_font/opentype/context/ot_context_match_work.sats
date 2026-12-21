staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"

datatype OtContextAtom =
      LiteralGlyph
    | LiteralClass

fun ot_context_missing{kind:int}(domain: OtLayoutDomain(kind)):<> OtContextMatch(kind)
fun ot_context_result{kind:int}{m:nat}(
    domain: OtLayoutDomain(kind),
    pattern: OtContextPatternOf(m)
):<> OtContextMatch(kind)
(* The pattern's runs lie inside its span (its type); against the proven window (s < k, 4*k <= c) and its
   input run (the w slots from s on, s + w <= k) a pattern that does not fit is a no-match (false). *)
fun ot_context_atoms_match{nb,c,k,s,w,m:nat | s < k; s + w <= k; 4 * k <= c; c <= SZ_MAX; m <= nb}(
    b: !BufN(nb),
    info: &OtContextInfoOf(m),
    p: OtContextPatternOf(nb),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int(w),
    atom: OtContextAtom
):<1> bool
fun ot_context_direct_match
    {kind:int}
    {nb,m:nat | m <= nb}
    {n:pos}
    {c,k,s,w:nat | s < k; s + w <= k; 4 * k <= c; c <= SZ_MAX}
(
    b: !BufN(nb),
    info: &OtContextInfoOf(m),
    domain: OtLayoutDomain(kind),
    cache: !OtCoverageCache(m, n, n),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int(w)
):<1> OtContextMatch(kind)
fun ot_context_sets_match
    {kind:int}
    {nb,o,l,m:nat | o + l <= nb; o + l <= SZ_MAX; m <= nb}
    {i:int}
    {c,k,s,w:nat | s < k; s + w <= k; 4 * k <= c; c <= SZ_MAX}
(
    b: !BufN(nb),
    sp: OtSpanAt(o, l),
    info: &OtContextInfoOf(m),
    domain: OtLayoutDomain(kind),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int(w),
    index: int(i),
    atom: OtContextAtom
):<1> OtContextMatch(kind)
