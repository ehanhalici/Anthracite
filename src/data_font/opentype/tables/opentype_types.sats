staload "mem.sats"
(* Work budget of the OpenType table validators and ingest passes: units of table rows a
   font may make them visit (rows fixed by the font counts). Every pass charges its rows
   against a remaining counter and an exhausted budget rejects the table with OtCapacity;
   it is a limit on untrusted work, not a recursion measure. *)
macdef OT_WORK_BUDGET = 268435456
(* Work budget of one gsub_ligatures_match call: rule and component comparisons a hostile
   font's ligature sets may cost before the query answers LigatureBudget (a miss). It is an
   honestly named limit on untrusted work, not a termination proof: the recursions it feeds
   carry their own structural metrics (rule count, component count). *)
macdef OT_LIGATURE_MATCH_BUDGET = 268435456
(* Borrowed descriptors refer to an immutable parent font buffer. Owners keep
   descriptors with that buffer; no subtable bytes are cloned or globally cached. *)
typedef OtSpan = @{offset=int,length=int}
(* A span of l bytes at offset o; inside the first n bytes of the image it is OtSpanOf(n),
   and a read inside it is an index the type checker proves (ot_u16n/ot_u32n), with no
   run-time check and no absent result. *)
typedef OtSpanAt(o:int,l:int) = @{offset=int(o),length=int(l)}
typedef OtSpanOf(n:int) = [o,l:nat | o + l <= n] OtSpanAt(o,l)
datatype OtChildKind = ChildMissing | ChildPresent | ChildInvalid
typedef OtChild = @{kind=OtChildKind,span=OtSpan}
typedef OtChildOf(n:int) = [o,l:nat | o + l <= n] @{kind=OtChildKind,span=OtSpanAt(o,l)}
datatype OtEncoding = OtList | OtRanges
datatype OtErrorReason = OtBounds | OtFormat | OtGlyphDomain | OtOrder | OtCoverageIndex | OtPadding
  | OtReference | OtUnsupported | OtCapacity
typedef OtError = @{reason=OtErrorReason,offset=int}
typedef OtRange = @{first=int,last=int,value=int}
(* A uint16 read at an offset the type does not fix: ok=false when it lies outside its span (value 0). *)
typedef OtWordRead = @{ok=bool,value=natLte(65535)}
typedef OtIndex = @{found=bool,index=int}
(* The coverage total t links a coverage to every table indexed by its glyph index: a found
   slot is typed [i | i < t]. OtCoverageInfo is the existential form for code that does not
   index by it. *)
typedef OtCoverageInfoOf(t:int) = @{span=OtSpan,encoding=OtEncoding,count=int,total=int(t)}
typedef OtCoverageInfo = [t:nat] OtCoverageInfoOf(t)
(* A coverage bound to the first m bytes of an image: its span inside them and its rows (list: 2 bytes
   each, ranges: 6 bytes each, after the 4-byte header) inside its span. Only the count of the stored
   encoding is nonzero; a query of it is a proven read with no run-time check. *)
typedef OtCoverageBoundOf(m:int,t:int) = [o,l,kl,kr:nat | o + l <= m; 4 + 2*kl <= l; 4 + 6*kr <= l]
  @{span=OtSpanAt(o,l),encoding=OtEncoding,list=int(kl),ranges=int(kr),total=int(t)}
typedef OtCoverageBound(m:int) = [t:nat] OtCoverageBoundOf(m,t)
datavtype OtSlotOf(t:int) = OtSlotMissing(t) | {i:nat | i < t} OtSlotAt(t) of int(i)
typedef OtClassInfo = @{span=OtSpan,encoding=OtEncoding,count=int,first=int,maximum=int}
datavtype OtCoverageRead = {t:nat} CoverageAccepted of OtCoverageInfoOf(t) | CoverageRejected of OtError
datavtype OtClassRead = ClassAccepted of OtClassInfo | ClassRejected of OtError
datatype OtPacking = OtBits2 | OtBits4 | OtBits8
typedef OtDeviceInfo = @{span=OtSpan,packing=OtPacking,first=int,last=int}
datavtype OtDeviceRead =
  | DeviceAccepted of OtDeviceInfo | DeviceVariation of (int,int) | DeviceRejected of OtError
typedef OtLookupFlags = @{rtl=bool,ignoreBase=bool,ignoreLigature=bool,ignoreMarks=bool,
  useMarkSet=bool,attachment=int}
datavtype OtFlagsRead = FlagsAccepted of OtLookupFlags | FlagsRejected of OtErrorReason
