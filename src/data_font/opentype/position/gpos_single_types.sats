staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
(* A uniform value is the one cached row (n >= 1); an indexed table has one row per covered
   glyph, so the coverage total t IS the row count: the coverage slot indexes the cache. *)
datatype GposSingleEncoding(t:int,n:int) =
  | {t,n:int | n >= 1} PositionUniform(t,n) | {t:int} PositionIndexed(t,t)
typedef GposSingleInfoOf(t:int,n:int) =
  @{coverage=OtCoverageInfoOf(t),encoding=GposSingleEncoding(t,n),glyphs=Nat}
datavtype GposSingle = {t,n:nat} GposSingle of (GposSingleInfoOf(t,n),OtValueCache(n,n))
datavtype GposSingleRead = PositionSingleAccepted of GposSingle | PositionSingleRejected of OtError
typedef GposSingleView = @{matched=bool,value=OtValueInfo}
