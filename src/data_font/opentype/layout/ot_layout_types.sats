staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
datatype OtLayoutDomain(int) = OtSubstitution(1) | OtPositioning(2)
datatype OtLookupKind(int) =
  | SubSingle(1) | SubMultiple(1) | SubAlternate(1) | SubLigature(1)
  | SubContext(1) | SubChained(1) | SubExtension(1) | SubReverse(1)
  | PosSingle(2) | PosPair(2) | PosCursive(2) | PosMarkBase(2) | PosMarkLigature(2)
  | PosMarkMark(2) | PosContext(2) | PosChained(2) | PosExtension(2)
(* Four printable ASCII bytes are serialization data, not string-valued modes. *)
typedef OtTag = @{code=int}
typedef OtRecordList = @{span=OtSpan,header=int,count=int}
typedef OtLayoutInfo = @{span=OtSpan,scripts=OtRecordList,features=OtRecordList,lookups=OtSpan,lookupCount=int,variations=OtChild}
typedef OtLanguageInfo = @{span=OtSpan,count=int,required=OtIndex}
typedef OtFeatureInfo = @{span=OtSpan,count=int,parameters=OtChild}
typedef OtGdefCapabilities = @{classes=bool,attachments=bool,markSets=int}
typedef OtLookupInfo(kind:int) = @{span=OtSpan,action=OtLookupKind(kind),
  flags=OtLookupFlags,count=int,markSet=int}
(* Phase 0 validates topology and lookup headers only. It is not an executable
   shaping table; subtable payloads and FeatureParams need their own readers. *)
datavtype OtLayoutTable(kind:int,phase:int) = OtLayoutStructure(kind,0) of OtLayoutInfo
datavtype OtLayoutRead(kind:int) =
  | LayoutAccepted(kind) of OtLayoutTable(kind,0) | LayoutRejected(kind) of OtError
(* Sorted four-byte tag words: n of them in a table of c >= 4n bytes. *)
datavtype OtFeatureSet = {c,n:nat | 4*n <= c} OtFeatureSet of (BufN(c),int(n))
datavtype OtFeatureSetRead = FeatureSetAccepted of OtFeatureSet | FeatureSetRejected of OtErrorReason
(* Ascending lookup IDs and CSR feature-owner indices, not per-glyph masks.
   Later script stages derive glyph eligibility from this preserved provenance.
   ids holds n words, offsets l+1 words (one per lookup index plus the end), owners m words:
   the capacities c1, c2, c3 carry that as 4*n <= c1, 4*(l+1) <= c2, 4*m <= c3. *)
datavtype OtStagePlan(kind:int) = {c1,c2,c3,l,n,m:nat | 4*n <= c1; 4*(l+1) <= c2; 4*m <= c3}
  OtStagePlan(kind) of (BufN(c1),BufN(c2),BufN(c3),int(l),int(n),int(m))
