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
typedef OtContextPatternAt(m:int,ic:int) = [o,l,ba,bc,ia,la,lc,aa,ac:nat |
    o + l <= m;
    o + l <= SZ_MAX;
    bc <= 65535;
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

typedef OtContextPatternOf(m:int) = [ic:nat | ic <= 65535] OtContextPatternAt(m, ic)
typedef OtContextPattern = [m:nat] OtContextPatternOf(m)

(* The pattern of a rule, or not held (the empty pattern): the words of the rule do not lie inside its span,
   which a validated rule never is. *)
typedef OtContextRuleOf(m:int) = [b:bool][ic:nat | ic <= 65535; b || ic == 0] @{
    held = bool(b),
    pattern = OtContextPatternAt(m, ic)
}

datavtype OtContextPatternRead(m:int) =
      PatternAccepted(m) of OtContextPatternOf(m)
    | PatternRejected(m) of OtError

(* The span of a context table, bound to the first m bytes of its image, and the c set offsets it holds after
   its h head bytes (none in format 3): the offset word of a set is a proven read. *)
typedef OtContextSetsAt(o:int,l:int,h:int,c:int) = @{
    span = OtSpanAt(o, l),
    header = int(h),
    count = int(c)
}

typedef OtContextSetsOf(m:int) =
    [o,l,h,c:nat |
        o + l <= m;
        o + l <= SZ_MAX;
        h <= 12;
        c <= 65535;
        h + 2 * c <= l
    ] OtContextSetsAt(o, l, h, c)

(* The descriptor of a context table bound to the first m bytes of its image (image = m): its span inside them
   with its set offsets, and its three class definitions bound to the same image, so a query reads them with no
   comparison. *)
typedef OtContextInfoOf(m:int) = @{
    image = int(m),
    sets = OtContextSetsOf(m),
    mode = OtContextMode,
    encoding = OtContextEncoding,
    floor = Sz,
    glyphs = OtGlyphCount,
    lookups = natLte(65535),
    backClass = OtClassDefBoundOf(m),
    inputClass = OtClassDefBoundOf(m),
    lookClass = OtClassDefBoundOf(m),
    pattern = OtContextPatternOf(m)
}

typedef OtContextInfo = [m:nat] OtContextInfoOf(m)

(* The program bound to the first m bytes of the image it was parsed from (m = the image's n): a holder of
   it that knows m <= the image it reads with queries with no comparison. *)
datavtype OtContextProgramOf(kind:int,m:int) =
    | {n:pos} OtContextProgramAt(kind, m) of (
          OtContextInfoOf(m),
          OtLayoutDomain(kind),
          OtCoverageCache(m, n, n)
      )

(* The longest runs of the patterns of a program: what a reusable context window must hold. *)
typedef OtContextLimits = @{
    back = natLte(65535),
    input = natLte(65535),
    look = natLte(65535)
}

datavtype OtContextBoundRead(kind:int,m:int) =
      ContextBoundAccepted(kind, m) of (OtContextProgramOf(kind, m), OtContextLimits)
    | ContextBoundRejected(kind, m) of OtError

(* How a match ended: a rule matched, none did, or the image read with does not hold a set or a rule of the
   validated table. The index says whether a rule matched. *)
datatype OtContextOutcomeOf(bool) =
    | ContextMatched(true)
    | ContextMissed(false)
    | ContextSetOutside(false)
    | ContextRuleOutside(false)

(* n = number of 4-byte action records of the matched rule at actions (a uint16 count). A matched rule takes at
   least the first glyph of the input. *)
typedef OtContextMatchOf(kind:int,n:int) = [f:bool][ic:nat |
    0 <= n;
    n <= 65535;
    ic <= 65535;
    ~f || 1 <= ic
] @{
    domain = OtLayoutDomain(kind),
    outcome = OtContextOutcomeOf(f),
    inputCount = int(ic),
    actions = OtSpan,
    actionCount = int(n)
}

typedef OtContextMatch(kind:int) = [n:nat] OtContextMatchOf(kind, n)

(* The match of a window whose input is w slots: a matched rule takes at most those. *)
typedef OtContextMatchIn(kind:int,w:int) = [f:bool][n,ic:nat |
    n <= 65535;
    ic <= 65535;
    ~f || (1 <= ic && ic <= w)
] @{
    domain = OtLayoutDomain(kind),
    outcome = OtContextOutcomeOf(f),
    inputCount = int(ic),
    actions = OtSpan,
    actionCount = int(n)
}

typedef OtContextAction(kind:int) = @{
    domain = OtLayoutDomain(kind),
    position = natLte(65535),
    lookup = natLte(65535)
}

(* An action record of a matched rule: found, or outside the rule's span (a font whose validated
   rule span does not hold its records; the caller rejects the match). *)
datavtype OtContextActionRead(kind:int) =
      ContextActionFound(kind) of OtContextAction(kind)
    | ContextActionOutside(kind)
