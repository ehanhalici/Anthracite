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
(* The word of a tag read from the font: ~1 for a word with its top bit set (ot_u32n), else >= 0. *)
typedef OtTagCode = [v:int | ~1 <= v] int(v)

typedef OtTag = @{
    code = int
}

(* A stored list: the header is 2 (the count word is the list's first) or 4 (a script table), the
   count a uint16 read from the list. *)
typedef OtRecordList = @{
    span = OtSpan,
    header = natLte(4),
    count = natLte(65535)
}

typedef OtLayoutInfo = @{
    span = OtSpan,
    scripts = OtRecordList,
    features = OtRecordList,
    lookups = OtSpan,
    lookupCount = natLte(65535),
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

(* The row of a record list a search found (a uint16), or none (row 0): the flag is tied to the row
   by the type. *)
typedef OtRecordIndexOf = [f:bool][i:int | (f && 0 <= i && i <= 65535) || (~f && i == 0)] @{
    found = bool(f),
    index = int(i)
}

typedef OtRecordHeadOf(n:int) =
    [o,l,h,c:nat | o + l <= n; h <= l; h <= 4; c <= 65535] OtRecordsAt(o, l, h, c)

typedef OtLayoutInfoOf(n:int) = [so,sl,lo,ll,lc:nat | so + sl <= n; lo + ll <= n; lc <= 65535] @{
    span = OtSpanAt(so, sl),
    scripts = OtRecordHeadOf(n),
    features = OtRecordHeadOf(n),
    lookups = OtSpanAt(lo, ll),
    lookupCount = int(lc),
    variations = OtChildOf(n)
}

(* A record list (a script list: header 2, a script table's language list: header 4) inside the first m bytes
   of the image. Its rows are inside its span only once a query compared them: the count is read from the
   font. *)
typedef OtRecordListOf(m:int) = [o,l,h,c:nat | o + l <= m; h <= 4; c <= 65535] @{
    span = OtSpanAt(o, l),
    header = int(h),
    count = int(c)
}

(* The required feature of a language system: found only when the word is not 0xFFFF. *)
typedef OtLanguageInfo = @{
    span = OtSpan,
    count = natLte(65535),
    required = OtIndexOf
}

typedef OtFeatureInfo = @{
    span = OtSpan,
    count = natLte(65535),
    parameters = OtChild
}

(* A language system and a feature table of the image's first m bytes: the span is inside them. *)
typedef OtLanguageInfoOf(m:int) = [o,l:nat | o + l <= m] @{
    span = OtSpanAt(o, l),
    count = natLte(65535),
    required = OtIndexOf
}

typedef OtFeatureInfoOf(m:int) = [o,l,c:nat | o + l <= m; c <= 65535] @{
    span = OtSpanAt(o, l),
    count = int(c),
    parameters = OtChildOf(m)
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

(* The table parsed over the image of m bytes: every span of it is inside the image and every count is a
   uint16 read from it, so a query of it over an image of at least m bytes reads with no run-time bind. *)
datavtype OtLayoutTableOf(kind:int,m:int) =
    {m:nat} OtLayoutStructureOf(kind, m) of OtLayoutInfoOf(m)

datavtype OtLayoutBoundRead(kind:int,n:int) =
      LayoutBoundAccepted(kind, n) of OtLayoutTableOf(kind, n)
    | LayoutBoundRejected(kind, n) of OtError

(* Sorted four-byte tag words: n of them in a table of c >= 4n bytes. *)
datavtype OtFeatureSet =
    {c,n:nat | 4 * n <= c; n <= 65535} OtFeatureSet of (BufN(c), int(n))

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

(* The feature that owns one slot of the owner table: an index into the feature table (a uint16). *)
typedef OtPlanOwner = natLte(65535)

(* The work budget (OT_WORK_BUDGET of opentype_types.sats) as a static bound: the owner edges of a
   plan never exceed the reference work its selection was charged. *)
stadef OT_WORK_MAX = 268435456

datavtype OtStagePlan(kind:int,n:int,m:int) =
    {n,m:nat | n <= 65535; m <= OT_WORK_MAX}{l,lo:addr} OtStagePlan(kind, n, m) of (
        arrayptr(OtPlanEntry(m), l, n),
        arrayptr(OtPlanOwner, lo, m),
        int(n),
        int(m)
    )
