staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"

(* A uniform value is the one cached row (n >= 1); an indexed table has one row per covered
   glyph, so the coverage total t IS the row count: the coverage slot indexes the cache. *)
datatype GposSingleEncoding(t:int,n:int) =
    | {t,n:int | n >= 1} PositionUniform(t, n)
    | {t:int} PositionIndexed(t, t)

(* The subtable bound to the first m bytes of its image (image = m): its coverage is bound to the same image. *)
typedef GposSingleInfoOf(m:int,t:int,n:int) = @{
    image = int(m),
    coverage = OtCoverageBoundOf(m, t),
    encoding = GposSingleEncoding(t, n),
    glyphs = Nat
}

datavtype GposSingle =
    {m,t,n:nat} GposSingle of (GposSingleInfoOf(m, t, n), OtValueCache(n, n))

datavtype GposSingleRead =
      PositionSingleAccepted of GposSingle
    | PositionSingleRejected of OtError

typedef GposSingleView = @{
    matched = bool,
    value = OtValueInfo
}
