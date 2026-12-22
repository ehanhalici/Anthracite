staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/private/ot_filled_table.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"

datatype GposPairProgress =
      PairContinueSecond
    | PairContinueFollowing

(* The two value formats of a pair record and the bytes of both values: the stride is their sum. *)
typedef GposPairFormatOf(x:int,y:int) = @{
    first = OtValueFormatOf(x),
    second = OtValueFormatOf(y),
    stride = int(x + y),
    progress = GposPairProgress
}

typedef GposPairFormat = [x,y:nat | x <= 16; y <= 16] GposPairFormatOf(x, y)

datavtype GposPairFormatRead =
      PairFormatAccepted of GposPairFormat
    | PairFormatRejected of OtError

typedef GposPairSet = @{
    span = OtSpan,
    count = natLte(65535),
    start = Nat,
    floor = Nat
}

(* Raw sets: one record per Format 1 PairSet in the order of the coverage slots, while the parse
   still accumulates the value-row total. Sets are consumed once into a GposPairTable. *)
vtypedef GposPairSets(n:int,i:int) = OtFilledTable(GposPairSet, n, i)

datavtype GposPairSetRead(n:int) =
    | PairSetsAccepted(n) of (GposPairSets(n, n), OtValueRows)
    | PairSetsRejected(n) of OtError

(* A checked set lies in the first m bytes of the image it was parsed from and owns the value rows
   [start, start+2*count) of a cache of r rows: both validated once per set at ingest, so the search of
   a set is a proven read of any image of at least m bytes and every row index of a found pair is below
   r by type. *)
typedef GposPairSetOf(m:int,r:int) = [o,l,s,c:nat |
    o + l <= m;
    o + l <= SZ_MAX;
    s + 2 * c <= r;
    c <= 65535
] @{
    span = OtSpanAt(o, l),
    count = int(c),
    start = int(s),
    floor = Nat
}

datavtype GposPairTable(m:int,n:int,r:int) =
    | {m,n,r:nat | n <= SZ_MAX}{l:addr} GposPairTable(m, n, r) of (
          arrayptr(GposPairSetOf(m, r), l, n),
          int(n)
      )

datavtype GposPairPartial(n:int) =
    | {i:nat | i <= n} PairValuesPartial(n) of OtValueCache(n, i)
    | PairValuesRejected(n) of OtError

(* The coverage and both class definitions are bound to the first m bytes of the image the subtable
   was parsed from: a query of them is a proven read of any image of at least m bytes. A table of explicit
   pairs has no class definition: its two are the vacant ones. *)
typedef GposPairInfoOf(m:int,t:int) = @{
    span = OtSpan,
    coverage = OtCoverageBoundOf(m, t),
    formats = GposPairFormat,
    firstClass = OtClassDefBoundOf(m),
    secondClass = OtClassDefBoundOf(m),
    firstCount = natLte(65535),
    secondCount = natLte(65535),
    glyphs = Nat
}

typedef GposPairInfo(m:int) = [t:nat] GposPairInfoOf(m, t)

(* The subtable bound to the first m bytes of its image. *)
datavtype GposPairsOf(m:int) =
    | {n,r:nat | r <= SZ_MAX} PairGlyphsAt(m) of (
          GposPairInfoOf(m, n),
          GposPairTable(m, n, r),
          OtValueCache(r, r)
      )
    | {n:nat | n <= SZ_MAX} PairClassesAt(m) of (GposPairInfo(m), OtValueCache(n, n))
    | PairNoOpClassesAt(m) of GposPairInfo(m)

datavtype GposPairBoundRead(m:int) =
      PairBoundAccepted(m) of GposPairsOf(m)
    | PairBoundRejected(m) of OtError

typedef GposPairView = @{
    matched = bool,
    first = OtValueInfo,
    second = OtValueInfo,
    progress = GposPairProgress
}
