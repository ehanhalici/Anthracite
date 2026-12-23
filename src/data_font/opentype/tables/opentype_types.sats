staload "mem.sats"
staload "foundation/arith.sats"

(* Work budget of the OpenType table validators and ingest passes: units of table rows a
   font may make them visit (rows fixed by the font counts). Every pass charges its rows
   against a remaining counter and an exhausted budget rejects the table with OtCapacity;
   it is a limit on untrusted work, not a recursion measure. *)
macdef OT_WORK_BUDGET = 268435456

(* The work budget as a static bound: the owner edges of a plan never exceed the reference work its
   selection was charged. What is left of a budget is a natural at most that, so spending a step of a
   budget proven non-empty subtracts without a check (the glyph passes use the same size, 2^28). *)
stadef OT_WORK_MAX = 268435456
typedef WorkLeft = [r:nat | r <= OT_WORK_MAX] int(r)

(* Work budget of one gsub_ligatures_match call: rule and component comparisons a hostile
   font's ligature sets may cost before the query answers LigatureBudget (a miss). It is an
   honestly named limit on untrusted work, not a termination proof: the recursions it feeds
   carry their own structural metrics (rule count, component count). *)
macdef OT_LIGATURE_MATCH_BUDGET = 268435456

(* Borrowed descriptors refer to an immutable parent font buffer. Owners keep
   descriptors with that buffer; no subtable bytes are cloned or globally cached. A descriptor
   states where its bytes start and how many they are, both naturals; that they lie inside an image
   is a fact of the image it is read with (ot_span_in). *)
typedef OtSpan = @{
    offset = Nat,
    length = Nat
}

(* A span of l bytes at offset o; inside the first n bytes of the image it is OtSpanOf(n),
   and a read inside it is an index the type checker proves (ot_u16_at/ot_u32_at), with no
   run-time check and no absent result. *)
typedef OtSpanAt(o:int,l:int) = @{
    offset = int(o),
    length = int(l)
}

typedef OtSpanOf(n:int) = [o,l:nat | o + l <= n] OtSpanAt(o, l)

(* The glyph count of a face (maxp.numGlyphs, a uint16) whose tables are read: 1..65535. A plain count
   is read into it once where the face enters (native_shape_cache_parse); no table parser tests it
   again. *)
typedef OtGlyphCount = [g:pos | g <= 65535] int(g)

datatype OtChildKind =
      ChildMissing
    | ChildPresent
    | ChildInvalid

typedef OtChild = @{
    kind = OtChildKind,
    span = OtSpan
}

typedef OtChildOf(n:int) = [o,l:nat | o + l <= n] @{
    kind = OtChildKind,
    span = OtSpanAt(o, l)
}

(* A child span that also lies in the first SZ_MAX bytes: the sums of its offset and its relative
   reads add without a check. A span of an image whose index the type bounds (BufN from the
   indexing owners) always does. *)
typedef OtChildSzOf(n:int) = [o,l:nat | o + l <= n; o + l <= SZ_MAX] @{
    kind = OtChildKind,
    span = OtSpanAt(o, l)
}

datatype OtEncoding =
      OtList
    | OtRanges

datatype OtErrorReason =
      OtBounds
    | OtFormat
    | OtGlyphDomain
    | OtOrder
    | OtCoverageIndex
    | OtPadding
    | OtReference
    | OtUnsupported
    | OtCapacity

typedef OtError = @{
    reason = OtErrorReason,
    offset = Nat
}

(* A uint16 read at an offset the type does not fix: ok=false when it lies outside its span (value 0). *)
typedef OtWordRead = [ok:bool][v:int | (ok && 0 <= v && v <= 65535) || (~ok && v == 0)] @{
    ok = bool(ok),
    value = int(v)
}

(* The three "not there" values of this module's found records, each written once (a macro: the
   expansion has no operator, so it is the same in a strict and a plain file). *)
macdef OT_WORD_MISS = @{ok = false, value = 0}
macdef OT_INDEX_MISS = @{found = false, index = 0}
macdef OT_SLOT_MISS = @{found = false, at = 0}

(* A found index, or none (index 0): the flag is tied to the index by the type. *)
typedef OtIndexOf = [f:bool][i:int | (f && i >= 0) || (~f && i == 0)] @{
    found = bool(f),
    index = int(i)
}

(* The coverage total t links a coverage to every table indexed by its glyph index: a found
   slot is typed [i | i < t]. OtCoverageInfo is the existential form for code that does not
   index by it. *)
typedef OtCoverageInfoOf(t:int) = @{
    span = OtSpan,
    encoding = OtEncoding,
    count = natLte(65535),
    total = int(t)
}

typedef OtCoverageInfo = [t:nat] OtCoverageInfoOf(t)

(* A coverage bound to the first m bytes of an image: its span inside them and its rows (list: 2 bytes
   each, ranges: 6 bytes each, after the head bytes: 4 for a coverage table) inside its span. Only the count
   of the stored encoding is nonzero; a query of it is a proven read with no run-time check. A coverage
   with rows has head 4 (a fact of the type); the query probes at the stored head, with no test of whether
   the encoding has rows (an empty search range is a miss). A coverage that
   is not there (a table the format omits) is the vacant one: empty span, head 0, no rows. *)
typedef OtCoverageBoundOf(m:int,t:int) = [o,l,h,kl,kr:nat |
    o + l <= m;
    o + l <= SZ_MAX;
    h + 2 * kl <= l;
    h + 6 * kr <= l;
    (kl == 0 && kr == 0) || h == 4
] @{
    span = OtSpanAt(o, l),
    head = int(h),
    encoding = OtEncoding,
    list = int(kl),
    ranges = int(kr),
    total = int(t)
}

typedef OtCoverageBound(m:int) = [t:nat] OtCoverageBoundOf(m, t)

(* A coverage slot, unboxed: @{found=true,at=i} with i < t, or @{found=false,at=0}. Match with
   @{found=true,at=i} / @{found=false,at=_}. *)
typedef OtSlotOf(t:int) = [f:bool][i:int | (f && i >= 0 && i < t) || (~f && i == 0)] @{
    found = bool(f),
    at = int(i)
}

(* A class definition bound to the first m bytes of an image (head: 6 bytes for a list, 4 for ranges): the
   same facts as a bound coverage, no run-time check on a query. The vacant one has no rows. *)
typedef OtClassDefBoundOf(m:int) = [o,l,h,kl,kr,f,x:nat |
    o + l <= m;
    o + l <= SZ_MAX;
    h + 2 * kl <= l;
    h + 6 * kr <= l;
    kl == 0 || h == 6;
    kr == 0 || h == 4;
    f <= 65535;
    x <= 65535
] @{
    image = int(m),
    span = OtSpanAt(o, l),
    head = int(h),
    encoding = OtEncoding,
    list = int(kl),
    ranges = int(kr),
    first = int(f),
    maximum = int(x)
}

(* The count, first glyph and largest class of a parsed definition are uint16 values (a parse
   never stores another). *)
typedef OtClassInfo = @{
    span = OtSpan,
    encoding = OtEncoding,
    count = natLte(65535),
    first = natLte(65535),
    maximum = natLte(65535)
}

datavtype OtCoverageRead =
      {t:nat} CoverageAccepted of OtCoverageInfoOf(t)
    | CoverageRejected of OtError

datavtype OtClassRead =
      ClassAccepted of OtClassInfo
    | ClassRejected of OtError

datatype OtPacking =
      OtBits2
    | OtBits4
    | OtBits8

typedef OtDeviceInfo = @{
    span = OtSpan,
    packing = OtPacking,
    first = natLte(65535),
    last = natLte(65535)
}

(* The pixels a device table adds at a size (0 outside its size range), a 2, 4 or 8 bit signed field; or not
   held (0 pixels): the image read with does not hold the entry's word, which a parsed table always does. *)
typedef OtDevicePixels = [h:bool][d:int | ~128 <= d; d <= 127; h || d == 0] @{
    held = bool(h),
    pixels = int(d)
}

datavtype OtDeviceRead =
    | DeviceAccepted of OtDeviceInfo
    | DeviceVariation of (natLte(65535), natLte(65535))
    | DeviceRejected of OtError

typedef OtLookupFlags = @{
    rtl = bool,
    ignoreBase = bool,
    ignoreLigature = bool,
    ignoreMarks = bool,
    useMarkSet = bool,
    attachment = natLte(65535)
}

datavtype OtFlagsRead =
      FlagsAccepted of OtLookupFlags
    | FlagsRejected of OtErrorReason
