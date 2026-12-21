staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"

(* The program bound to the image it is parsed from (m = the image's n), for a holder that compares m once. *)
fun ot_context_parse_bound{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: OtGlyphCount,
    lookups: natLte(65535),
    domain: OtLayoutDomain(kind),
    mode: OtContextMode
):<1> OtContextBoundRead(kind, nb)
(* Logical uint32 glyph IDs in the same font domain, with context flags already applied by the caller.
   The current glyph is not filtered out. The program is bound to the first m bytes of the image: m <= n is
   the caller's fact, so no comparison is made. inputLimit is the selected input prefix (the w slots from
   start on, inside the window); backtrack/lookahead
   still see their real glyphs. A blocked long rule must allow a later shorter rule, without encoding
   unselected nodes as fabricated/invalid glyph IDs. *)
fun ot_context_match_bounded_at
    {kind:int}
    {n,m,c:nat | m <= n; c <= SZ_MAX}
    {k,s,w:nat | s + w <= k; 4 * k <= c}
(
    b: !BufN(n),
    program: !OtContextProgramOf(kind, m),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int(w)
):<1> OtContextMatch(kind)
(* Whether a window whose first input glyph is `glyph` can match. False only when the glyph is outside
   the primary coverage (formats 1 and 2) or the first input coverage (format 3): every match of such a
   window is a no-match, so a caller may skip gathering it. Unsure cases answer true. *)
fun ot_context_may_start_at{kind:int}{n,m:nat | m <= n}(
    b: !BufN(n),
    program: !OtContextProgramOf(kind, m),
    glyph: natLte(65535)
):<1> bool
(* Query once at ingestion to size a reusable context window. *)
fun ot_context_limits_at{kind:int}{n,m:nat | m <= n}(
    b: !BufN(n),
    program: !OtContextProgramOf(kind, m)
):<1> OtContextLimits
fun ot_context_dispose_of{kind:int}{m:nat}(program: OtContextProgramOf(kind, m)):<1> void
fun ot_context_action{kind:int}{n,i:nat | i < n}(
    b: !Buf,
    result: OtContextMatchOf(kind, n),
    index: int(i)
):<1> OtContextActionRead(kind)
fun ot_context_action_n{kind:int}{bn,n,i:nat | i < n}(
    b: !BufN(bn),
    result: OtContextMatchOf(kind, n),
    index: int(i)
):<1> OtContextActionRead(kind)
