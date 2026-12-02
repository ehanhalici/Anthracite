staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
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
datavtype GposPairSets(int,int) =
    | {n,i:nat | i <= n}{l:addr} GposPairSets(n, i) of (arrayptr(GposPairSet, l, n), int(n), int(i))

datavtype GposPairSetRead(n:int) =
    | PairSetsAccepted(n) of (GposPairSets(n, n), Nat)
    | PairSetsRejected(n) of OtError

(* A checked set owns the value rows [start, start+2*count) of a cache of m rows: validated once
   per set at ingest, so every row index of a found pair is below m by type. *)
typedef GposPairSetOf(m:int) = [s,c:nat | s + 2 * c <= m; c <= 65535] @{
    span = OtSpan,
    count = int(c),
    start = int(s),
    floor = Nat
}

datavtype GposPairTable(n:int,m:int) =
    | {n,m:nat}{l:addr} GposPairTable(n, m) of (arrayptr(GposPairSetOf(m), l, n), int(n))

datavtype GposPairPartial(n:int) =
    | {i:nat | i <= n} PairValuesPartial(n) of OtValueCache(n, i)
    | PairValuesRejected(n) of OtError

typedef GposPairInfoOf(t:int) = @{
    span = OtSpan,
    coverage = OtCoverageInfoOf(t),
    formats = GposPairFormat,
    firstClass = OtClassInfo,
    secondClass = OtClassInfo,
    firstCount = natLte(65535),
    secondCount = natLte(65535),
    glyphs = Nat
}

typedef GposPairInfo = [t:nat] GposPairInfoOf(t)

datavtype GposPairs =
    | {n,m:nat} PairGlyphs of (GposPairInfoOf(n), GposPairTable(n, m), OtValueCache(m, m))
    | {n:nat} PairClasses of (GposPairInfo, OtValueCache(n, n))
    | PairNoOpClasses of GposPairInfo

datavtype GposPairRead =
      PairAccepted of GposPairs
    | PairRejected of OtError

typedef GposPairView = @{
    matched = bool,
    first = OtValueInfo,
    second = OtValueInfo,
    progress = GposPairProgress
}
