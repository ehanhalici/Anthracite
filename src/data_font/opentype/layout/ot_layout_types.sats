staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"

datatype OtLayoutDomain(int) =
      OtSubstitution(1)
    | OtPositioning(2)

datatype OtLookupKind(int) =
    | SubSingle(1)
    | SubMultiple(1)
    | SubAlternate(1)
    | SubLigature(1)
    | SubContext(1)
    | SubChained(1)
    | SubExtension(1)
    | SubReverse(1)
    | PosSingle(2)
    | PosPair(2)
    | PosCursive(2)
    | PosMarkBase(2)
    | PosMarkLigature(2)
    | PosMarkMark(2)
    | PosContext(2)
    | PosChained(2)
    | PosExtension(2)

(* Four printable ASCII bytes are serialization data, not string-valued modes. *)
typedef OtTag = @{
    code = int
}

typedef OtRecordList = @{
    span = OtSpan,
    header = int,
    count = int
}

typedef OtLayoutInfo = @{
    span = OtSpan,
    scripts = OtRecordList,
    features = OtRecordList,
    lookups = OtSpan,
    lookupCount = int,
    variations = OtChild
}

(* The same descriptors over the image of n bytes while the table is parsed: every span is
   inside the image and every count is a uint16 read from it. A record list's rows (6 bytes
   from header) are proven inside its span (OtRecordsAt) once the list is validated. *)
typedef OtRecordsAt(o:int,l:int,h:int,c:int) = @{
    span = OtSpanAt(o, l),
    header = int(h),
    count = int(c)
}

typedef OtRecordHeadOf(n:int) =
    [o,l,h,c:nat | o + l <= n; h <= l; c <= 65535] OtRecordsAt(o, l, h, c)

typedef OtLayoutInfoOf(n:int) = [so,sl,lo,ll,lc:nat | so + sl <= n; lo + ll <= n; lc <= 65535] @{
    span = OtSpanAt(so, sl),
    scripts = OtRecordHeadOf(n),
    features = OtRecordHeadOf(n),
    lookups = OtSpanAt(lo, ll),
    lookupCount = int(lc),
    variations = OtChildOf(n)
}

typedef OtLanguageInfo = @{
    span = OtSpan,
    count = int,
    required = OtIndex
}

typedef OtFeatureInfo = @{
    span = OtSpan,
    count = int,
    parameters = OtChild
}

typedef OtGdefCapabilities = @{
    classes = bool,
    attachments = bool,
    markSets = int
}

typedef OtLookupInfo(kind:int) = @{
    span = OtSpan,
    action = OtLookupKind(kind),
    flags = OtLookupFlags,
    count = natLte(65535),
    markSet = natLte(65535)
}

(* Phase 0 validates topology and lookup headers only. It is not an executable
   shaping table; subtable payloads and FeatureParams need their own readers. *)
datavtype OtLayoutTable(kind:int,phase:int) =
    OtLayoutStructure(kind, 0) of OtLayoutInfo

datavtype OtLayoutRead(kind:int) =
    | LayoutAccepted(kind) of OtLayoutTable(kind, 0)
    | LayoutRejected(kind) of OtError

(* Sorted four-byte tag words: n of them in a table of c >= 4n bytes. *)
datavtype OtFeatureSet =
    {c,n:nat | 4 * n <= c} OtFeatureSet of (BufN(c), int(n))

datavtype OtFeatureSetRead =
      FeatureSetAccepted of OtFeatureSet
    | FeatureSetRejected of OtErrorReason

(* Ascending lookup IDs and CSR feature-owner indices, not per-glyph masks.
   Later script stages derive glyph eligibility from this preserved provenance.
   One entry per planned lookup, in ascending lookup order: the feature owners of
   that lookup are the count words from start of the owner table, which holds m
   words. The entry carries its lookup index k >= 0 and start + count <= m as type facts (checked once while
   the plan is built), so a reader never tests an owner slot. *)
typedef OtPlanEntry(m:int) = [k,s,c:nat | s + c <= m] @{
    lookup = int(k),
    start = int(s),
    count = int(c)
}

datavtype OtStagePlan(kind:int,n:int,m:int) =
    {n,m,c:nat | 4 * m <= c}{l:addr} OtStagePlan(kind, n, m) of (
        arrayptr(OtPlanEntry(m), l, n),
        BufN(c),
        int(n),
        int(m)
    )
