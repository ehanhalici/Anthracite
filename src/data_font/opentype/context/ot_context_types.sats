staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"

datatype OtContextMode =
      ContextPlain
    | ContextChained

datatype OtContextEncoding =
      ContextGlyphs
    | ContextClasses
    | ContextCoverages

(* The positions and counts of one pattern inside its span (a rule, or the format 3 table), bound to the
   first m bytes of the image: the back run (ba, bc words), the input run (ia, ic - 1 stored words: ic
   counts the first glyph, which a rule does not store; format 3 stores all ic), the look run (la, lc words)
   and the action records at aa. Every count is a uint16; the three word runs lie inside the span, so a
   match reads them with no comparison. The action records are checked where they are read (ot_context_action_n),
   so only the position aa is bounded. A pattern with no input (ic = 0) is the empty one: no match. *)
typedef OtContextPatternOf(m:int) = [o,l,ba,bc,ia,ic,la,lc,aa,ac:nat |
    o + l <= m;
    o + l <= SZ_MAX;
    bc <= 65535;
    ic <= 65535;
    lc <= 65535;
    ac <= 65535;
    ba + 2 * bc <= l;
    ia + 2 * ic <= l + 2;
    la + 2 * lc <= l;
    aa <= 1048575
] @{
    span = OtSpanAt(o, l),
    backAt = int(ba),
    backCount = int(bc),
    inputAt = int(ia),
    inputCount = int(ic),
    lookAt = int(la),
    lookCount = int(lc),
    actionsAt = int(aa),
    actionCount = int(ac)
}

typedef OtContextPattern = [m:nat] OtContextPatternOf(m)

datavtype OtContextPatternRead(m:int) =
      PatternAccepted(m) of OtContextPatternOf(m)
    | PatternRejected(m) of OtError

(* The descriptor of a context table bound to the first m bytes of its image (image = m): its span inside them and
   its three class definitions bound to the same image, so a query reads them with no comparison. *)
typedef OtContextInfoOf(m:int) = [o,l:nat | o + l <= m; o + l <= SZ_MAX] @{
    image = int(m),
    span = OtSpanAt(o, l),
    mode = OtContextMode,
    encoding = OtContextEncoding,
    setHeader = natLte(12),
    setCount = natLte(65535),
    floor = Sz,
    glyphs = int,
    lookups = int,
    backClass = OtClassDefBoundOf(m),
    inputClass = OtClassDefBoundOf(m),
    lookClass = OtClassDefBoundOf(m),
    pattern = OtContextPatternOf(m)
}

typedef OtContextInfo = [m:nat] OtContextInfoOf(m)

datavtype OtContextProgram(kind:int) =
    | {m:nat}{n:pos} OtContextProgram(kind) of (
          OtContextInfoOf(m),
          OtLayoutDomain(kind),
          OtCoverageCache(m, n, n)
      )

(* The same program bound to the first m bytes of the image it was parsed from: a holder of it that knows
   m <= the image it reads with queries with no comparison. *)
datavtype OtContextProgramOf(kind:int,m:int) =
    | {n:pos} OtContextProgramAt(kind, m) of (
          OtContextInfoOf(m),
          OtLayoutDomain(kind),
          OtCoverageCache(m, n, n)
      )

datavtype OtContextBoundRead(kind:int,m:int) =
      ContextBoundAccepted(kind, m) of OtContextProgramOf(kind, m)
    | ContextBoundRejected(kind, m) of OtError

datavtype OtContextRead(kind:int) =
      ContextAccepted(kind) of OtContextProgram(kind)
    | ContextRejected(kind) of OtError

(* n = number of 4-byte action records of the matched rule at actions (a uint16 count). *)
typedef OtContextMatchOf(kind:int,n:int) = [0 <= n; n <= 65535] @{
    domain = OtLayoutDomain(kind),
    matched = bool,
    inputCount = int,
    actions = OtSpan,
    actionCount = int(n),
    rule = int
}

typedef OtContextMatch(kind:int) = [n:nat] OtContextMatchOf(kind, n)

typedef OtContextAction(kind:int) = @{
    domain = OtLayoutDomain(kind),
    position = int,
    lookup = int
}

(* An action record of a matched rule: found, or outside the rule's span (a font whose validated
   rule span does not hold its records; the caller rejects the match). *)
datavtype OtContextActionRead(kind:int) =
      ContextActionFound(kind) of OtContextAction(kind)
    | ContextActionOutside(kind)

typedef OtContextLimits = @{
    back = int,
    input = int,
    look = int
}
