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
(* The word of a tag read from the font: ~1 for a word with its top bit set (ot_u32_at), else >= 0. *)
typedef OtTagCode = [v:int | ~1 <= v] int(v)

typedef OtTag = @{
    code = OtTagCode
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

(* The row i < c of a record list of c rows a search found, or none (row 0): the flag is tied to the row
   by the type. *)
typedef OtRecordIndexOf(c:int) = [f:bool][i:int | (f && 0 <= i && i < c) || (~f && i == 0)] @{
    found = bool(f),
    index = int(i)
}

typedef OtRecordHeadOf(n:int) =
    [o,l,h,c:nat | o + l <= n; h <= l; h <= 4; c <= 65535] OtRecordsAt(o, l, h, c)

(* A record list whose rows (6 bytes from header) lie inside its span: a validated one. *)
typedef OtRecordFitAt(n:int,c:int) =
    [o,l,h:nat | o + l <= n; h <= 4; c <= 65535; h + 6 * c <= l] OtRecordsAt(o, l, h, c)

typedef OtRecordFitOf(n:int) = [c:nat] OtRecordFitAt(n, c)

typedef OtLayoutInfoAt(n:int,so:int,sl:int,ro:int,rl:int,rh:int,rc:int,fo:int,fl:int,fh:int,fc:int,lo:int,ll:int,lc:int) = @{
    span = OtSpanAt(so, sl),
    scripts = OtRecordsAt(ro, rl, rh, rc),
    features = OtRecordsAt(fo, fl, fh, fc),
    lookups = OtSpanAt(lo, ll),
    lookupCount = int(lc),
    variations = OtChildOf(n)
}

typedef OtLayoutInfoOf(n:int) =
    [so,sl,ro,rl,rh,rc,fo,fl,fh,fc,lo,ll,lc:nat |
        so + sl <= n;
        ro + rl <= n;
        rh <= rl;
        rh <= 4;
        rc <= 65535;
        fo + fl <= n;
        fh <= fl;
        fh <= 4;
        fc <= 65535;
        lo + ll <= n;
        lc <= 65535
    ] OtLayoutInfoAt(n, so, sl, ro, rl, rh, rc, fo, fl, fh, fc, lo, ll, lc)

(* The descriptors of a parsed table of fc features: its lookup list also holds its count of offset words
   and its script and feature lists their rows, facts the validation checks first (OtLookupsWork,
   OtRecordsWork). *)
typedef OtLayoutTableInfoAt(n:int,fc:int) =
    [so,sl,ro,rl,rh,rc,fo,fl,fh,lo,ll,lc:nat |
        so + sl <= n;
        ro + rl <= n;
        rh <= rl;
        rh <= 4;
        rc <= 65535;
        rh + 6 * rc <= rl;
        fo + fl <= n;
        fh <= 4;
        fc <= 65535;
        fh + 6 * fc <= fl;
        lo + ll <= n;
        lc <= 65535;
        2 + 2 * lc <= ll
    ] OtLayoutInfoAt(n, so, sl, ro, rl, rh, rc, fo, fl, fh, fc, lo, ll, lc)

(* The validation of a lookup list of l bytes and c lookups: done only when the list holds its c offset
   words. *)
datavtype OtLookupsWork(l:int,c:int) =
    | {2 + 2 * c <= l} LookupsWorkDone(l, c) of ()
    | LookupsWorkRejected(l, c) of OtError

(* The validation of a script or feature list of l bytes, header h and c records: done only when its
   rows lie inside it. *)
datavtype OtRecordsWork(l:int,h:int,c:int) =
    | {h + 6 * c <= l} RecordsWorkDone(l, h, c) of ()
    | RecordsWorkRejected(l, h, c) of OtError

(* A record list (a script list: header 2, a script table's language list: header 4) inside the first m bytes
   of the image. Its rows are inside its span only once a query compared them: the count is read from the
   font. *)
typedef OtRecordListOf(m:int) = [o,l,h,c:nat | o + l <= m; h <= 4; c <= 65535] @{
    span = OtSpanAt(o, l),
    header = int(h),
    count = int(c)
}

(* The language system a script names, read from its child once: none, one whose head (6 bytes) lies inside
   its span, or one no plan takes (an offset outside the script, or a span shorter than the head). Nullary
   constructors: no allocation. *)
datatype OtLanguageKind(l:int) =
    | LanguageMissing(l) of ()
    | {6 <= l} LanguagePresent(l) of ()
    | LanguageOutside(l) of ()

typedef OtLanguageOf(m:int) = [o,l:nat | o + l <= m] @{
    kind = OtLanguageKind(l),
    span = OtSpanAt(o, l)
}

(* The head of a language system. The required feature (a uint16) is found only when its word is not
   0xFFFF. *)
typedef OtLanguageInfo = @{
    count = natLte(65535),
    required = OtRecordIndexOf(65535)
}

(* A feature table of the image's first m bytes: its count of lookup indices is read only when the head and
   the indices lie inside its span; otherwise it is outside (count 0). *)
datatype OtFeatureKind(l:int,c:int) =
    | {4 + 2 * c <= l} FeaturePresent(l, c) of ()
    | FeatureOutside(l, c) of ()

typedef OtFeatureInfoOf(m:int) = [o,l,c:nat | o + l <= m; c <= 65535] @{
    kind = OtFeatureKind(l, c),
    span = OtSpanAt(o, l),
    count = int(c)
}

typedef OtGdefCapabilities = @{
    classes = bool,
    attachments = bool,
    markSets = natLte(65535)
}

typedef OtLookupInfo(kind:int) = @{
    span = OtSpan,
    action = OtLookupKind(kind),
    flags = OtLookupFlags,
    count = natLte(65535),
    markSet = natLte(65535)
}

(* The table of fc features parsed over the image of m bytes: every span of it is inside the image and
   every count is a uint16 read from it, so a query of it over an image of at least m bytes reads with no
   run-time bind. *)
datavtype OtLayoutTableAt(kind:int,m:int,fc:int) =
    {m,fc:nat} OtLayoutStructureOf(kind, m, fc) of OtLayoutTableInfoAt(m, fc)

vtypedef OtLayoutTableOf(kind:int,m:int) = [fc:nat] OtLayoutTableAt(kind, m, fc)

datavtype OtLayoutBoundRead(kind:int,n:int) =
      {fc:nat} LayoutBoundAccepted(kind, n) of OtLayoutTableAt(kind, n, fc)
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
   words. The entry carries its lookup index k (a uint16) and start + count <= m as type facts (checked once while
   the plan is built), so a reader never tests an owner slot. *)
typedef OtPlanEntry(m:int) = [k,s,c:nat | k <= 65535; s + c <= m] @{
    lookup = int(k),
    start = int(s),
    count = int(c)
}

(* The feature that owns one slot of the owner table: a row of the table's list of f features. *)
typedef OtPlanOwner(f:int) = natLt(f)

(* The plan of a table of f features. *)
datavtype OtStagePlanAt(kind:int,n:int,m:int,f:int) =
    {n,m,f:nat | n <= 65535; m <= OT_WORK_MAX}{l,lo:addr} OtStagePlan(kind, n, m, f) of (
        arrayptr(OtPlanEntry(m), l, n),
        arrayptr(OtPlanOwner(f), lo, m),
        int(n),
        int(m)
    )

vtypedef OtStagePlan(kind:int,n:int,m:int) = [f:nat] OtStagePlanAt(kind, n, m, f)
