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

typedef OtContextPattern = @{
    span = OtSpan,
    backAt = int,
    backCount = natLte(65535),
    inputAt = int,
    inputCount = natLte(65535),
    lookAt = int,
    lookCount = natLte(65535),
    actionsAt = int,
    actionCount = natLte(65535)
}

datavtype OtContextPatternRead =
      PatternAccepted of OtContextPattern
    | PatternRejected of OtError

(* The descriptor of a context table bound to the first m bytes of its image (image = m): its span inside them and
   its three class definitions bound to the same image, so a query reads them with no comparison. *)
typedef OtContextInfoOf(m:int) = [o,l:nat | o + l <= m] @{
    image = int(m),
    span = OtSpanAt(o, l),
    mode = OtContextMode,
    encoding = OtContextEncoding,
    setHeader = int,
    setCount = int,
    floor = int,
    glyphs = int,
    lookups = int,
    backClass = OtClassDefBoundOf(m),
    inputClass = OtClassDefBoundOf(m),
    lookClass = OtClassDefBoundOf(m),
    pattern = OtContextPattern
}

typedef OtContextInfo = [m:nat] OtContextInfoOf(m)

datavtype OtContextProgram(kind:int) =
    | {m:nat}{n:pos} OtContextProgram(kind) of (
          OtContextInfoOf(m),
          OtLayoutDomain(kind),
          OtCoverageCache(m, n, n)
      )

datavtype OtContextRead(kind:int) =
      ContextAccepted(kind) of OtContextProgram(kind)
    | ContextRejected(kind) of OtError

(* n = number of 4-byte action records of the matched rule at actions. *)
typedef OtContextMatchOf(kind:int,n:int) = @{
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
