staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
datatype OtContextMode = ContextPlain | ContextChained
datatype OtContextEncoding = ContextGlyphs | ContextClasses | ContextCoverages
typedef OtContextPattern = @{span=OtSpan,backAt=int,backCount=natLte(65535),inputAt=int,inputCount=natLte(65535),
  lookAt=int,lookCount=natLte(65535),actionsAt=int,actionCount=natLte(65535)}
datavtype OtContextPatternRead = PatternAccepted of OtContextPattern | PatternRejected of OtError
typedef OtContextInfo = @{span=OtSpan,mode=OtContextMode,encoding=OtContextEncoding,
  setHeader=int,setCount=int,floor=int,glyphs=int,lookups=int,backClass=OtClassInfo,
  inputClass=OtClassInfo,lookClass=OtClassInfo,pattern=OtContextPattern}
datavtype OtContextProgram(kind:int) =
  | {n:pos} OtContextProgram(kind) of (OtContextInfo,OtLayoutDomain(kind),OtCoverageCache(n,n))
datavtype OtContextRead(kind:int) = ContextAccepted(kind) of OtContextProgram(kind) | ContextRejected(kind) of OtError
(* n = number of 4-byte action records of the matched rule at actions. *)
typedef OtContextMatchOf(kind:int,n:int) = @{domain=OtLayoutDomain(kind),matched=bool,
  inputCount=int,actions=OtSpan,actionCount=int(n),rule=int}
typedef OtContextMatch(kind:int) = [n:nat] OtContextMatchOf(kind,n)
typedef OtContextAction(kind:int) = @{domain=OtLayoutDomain(kind),position=int,lookup=int}
(* An action record of a matched rule: found, or outside the rule's span (a font whose validated
   rule span does not hold its records; the caller rejects the match). *)
datavtype OtContextActionRead(kind:int) = ContextActionFound(kind) of OtContextAction(kind) | ContextActionOutside(kind)
typedef OtContextLimits = @{back=int,input=int,look=int}
