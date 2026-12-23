staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"

datatype OtContextAtom =
      LiteralGlyph
    | LiteralClass

fun ot_context_missing{kind:int}{w:nat}(domain: OtLayoutDomain(kind)):<> OtContextMatchIn(kind, w)
(* No match, and why. *)
fun ot_context_refused{kind:int}{w:nat}(
    domain: OtLayoutDomain(kind),
    outcome: OtContextOutcomeOf(false)
):<> OtContextMatchIn(kind, w)
fun ot_context_result{kind:int}{w,m:nat}{ic:nat | 1 <= ic; ic <= w; ic <= 65535}(
    domain: OtLayoutDomain(kind),
    pattern: OtContextPatternAt(m, ic)
):<> OtContextMatchIn(kind, w)
(* The pattern's runs lie inside its span (its type); against the proven window (s < k, 4*k <= c) and its
   input run (the w slots from s on, s + w <= k) a pattern that does not fit is a no-match (false). *)
fun ot_context_atoms_match
    {nb,c,k,s,w,m:nat | s < k; s + w <= k; 4 * k <= c; c <= SZ_MAX; m <= nb}
    {ic:nat | ic <= 65535}
(
    b: !BufN(nb),
    info: &OtContextInfoOf(m),
    p: OtContextPatternAt(nb, ic),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int(w),
    atom: OtContextAtom
):<1> [r:bool | ~r || (1 <= ic && ic <= w)] bool(r)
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
):<1> OtContextMatchIn(kind, w)
fun ot_context_sets_match
    {kind:int}
    {nb,m:nat | m <= nb}
    {i:int}
    {c,k,s,w:nat | s < k; s + w <= k; 4 * k <= c; c <= SZ_MAX}
(
    b: !BufN(nb),
    info: &OtContextInfoOf(m),
    domain: OtLayoutDomain(kind),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int(w),
    index: int(i),
    atom: OtContextAtom
):<1> OtContextMatchIn(kind, w)
