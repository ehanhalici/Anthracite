staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"

fun ot_context_parse{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int,
    lookups: int,
    domain: OtLayoutDomain(kind),
    mode: OtContextMode
): OtContextRead(kind)
(* The same over the indexed image: the parse binds nothing further, every table is a typed child. *)
fun ot_context_parse_n{kind:int}{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    glyphs: int,
    lookups: int,
    domain: OtLayoutDomain(kind),
    mode: OtContextMode
): OtContextRead(kind)
(* The program bound to the image it is parsed from (m = the image's n), for a holder that compares m once. *)
fun ot_context_parse_bound{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int,
    lookups: int,
    domain: OtLayoutDomain(kind),
    mode: OtContextMode
): OtContextBoundRead(kind, nb)
(* Logical uint32 glyph IDs in the same font domain, with context flags already
   applied by the caller. The current glyph is not filtered out. *)
fun ot_context_match_n{kind:int}{n,c:nat}(
    b: !BufN(n),
    program: !OtContextProgram(kind),
    input: !BufN(c),
    count: int,
    start: int
): OtContextMatch(kind)
(* inputLimit is the selected input prefix; backtrack/lookahead still see
   their real glyphs. A blocked long rule must allow a later shorter rule,
   without encoding unselected nodes as fabricated/invalid glyph IDs. *)
fun ot_context_match_bounded_n{kind:int}{n,c:nat}(
    b: !BufN(n),
    program: !OtContextProgram(kind),
    input: !BufN(c),
    count: int,
    start: int,
    inputLimit: int
): OtContextMatch(kind)
(* Whether a window whose first input glyph is `glyph` can match. False only when the glyph is outside
   the primary coverage (formats 1 and 2) or the first input coverage (format 3): every match of such a
   window is a no-match, so a caller may skip gathering it. Unsure cases answer true. *)
fun ot_context_may_start{kind:int}{n:nat}(
    b: !BufN(n),
    program: !OtContextProgram(kind),
    glyph: int
): bool
(* The same over a program bound to the first m bytes of the image: m <= n is the caller's fact, so no
   comparison is made. *)
fun ot_context_match_bounded_at{kind:int}{n,m,c:nat | m <= n}(
    b: !BufN(n),
    program: !OtContextProgramOf(kind, m),
    input: !BufN(c),
    count: int,
    start: int,
    inputLimit: int
): OtContextMatch(kind)
fun ot_context_may_start_at{kind:int}{n,m:nat | m <= n}(
    b: !BufN(n),
    program: !OtContextProgramOf(kind, m),
    glyph: int
): bool
fun ot_context_limits_at{kind:int}{n,m:nat | m <= n}(
    b: !BufN(n),
    program: !OtContextProgramOf(kind, m)
): OtContextLimits
fun ot_context_dispose_of{kind:int}{m:nat}(program: OtContextProgramOf(kind, m)): void
(* Query once at ingestion to size a reusable context window. *)
fun ot_context_limits{kind:int}(b: !Buf, program: !OtContextProgram(kind)): OtContextLimits
fun ot_context_limits_n{kind:int}{n:nat}(
    b: !BufN(n),
    program: !OtContextProgram(kind)
): OtContextLimits
fun ot_context_action{kind:int}{n,i:nat | i < n}(
    b: !Buf,
    result: OtContextMatchOf(kind, n),
    index: int(i)
): OtContextActionRead(kind)
fun ot_context_action_n{kind:int}{bn,n,i:nat | i < n}(
    b: !BufN(bn),
    result: OtContextMatchOf(kind, n),
    index: int(i)
): OtContextActionRead(kind)
fun ot_context_dispose{kind:int}(program: OtContextProgram(kind)): void
