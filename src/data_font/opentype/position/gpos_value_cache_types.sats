staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/private/ot_filled_table.sats"

(* The value rows the work budget holds: OT_WORK_BUDGET bytes of 176-byte rows (the layout of
   OtValueInfo, which gpos_pair_stress_cases tests against the budget), an exact quotient. A count
   within it is a size, and the row total of the pair sets stays within it. *)
stadef OT_VALUE_ROWS_MAX = 1525201

macdef OT_VALUE_ROWS_LIMIT = 1525201

typedef OtValueRows = [t:nat | t <= OT_VALUE_ROWS_MAX] int(t)

vtypedef OtValueCache(n:int,i:int) = OtFilledTable(OtValueInfo, n, i)

datavtype OtValueCacheRead(m:int) =
    | ValueCacheAccepted(m) of OtValueCache(m, m)
    | ValueCacheRejected(m) of OtError
