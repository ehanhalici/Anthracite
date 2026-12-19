staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/private/ot_filled_table.sats"

vtypedef OtValueCache(n:int,i:int) = OtFilledTable(OtValueInfo, n, i)

datavtype OtValueCacheRead(m:int) =
    | ValueCacheAccepted(m) of OtValueCache(m, m)
    | ValueCacheRejected(m) of OtError
