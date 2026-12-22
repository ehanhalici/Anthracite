staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"

(* A count the work budget holds is a natural within OT_VALUE_ROWS_MAX, by the type. *)
fun ot_value_cache_capacity{c:int}(
    count: int(c)
):<> [r:bool | ~r || (0 <= c && c <= OT_VALUE_ROWS_MAX)] bool(r)
fun ot_value_cache_make{n:nat | n <= SZ_MAX}(count: int(n)):<1> OtValueCache(n, 0)
fun ot_value_cache_count{n,i:nat}(cache: !OtValueCache(n, i)):<> [n <= SZ_MAX] int(n)
fun ot_value_cache_filled{n,i:nat}(cache: !OtValueCache(n, i)):<> int(i)
fun ot_value_cache_append{n,i:nat | i < n}(
    cache: OtValueCache(n, i),
    value: OtValueInfo
):<!wrt> OtValueCache(n, i + 1)
fun ot_value_cache_get{n,i:nat | i < n}(cache: !OtValueCache(n, n), index: int(i)):<> OtValueInfo
fun ot_value_cache_dispose{n,i:nat}(cache: OtValueCache(n, i)):<1> void
(* The same for an offset and a floor inside the span (m rows of the format from the offset, none
   past the floor, are the face's own test). *)
fun ot_value_cache_read_at{n,o,l,a,fl,m,z:nat | o + l <= n; o + l <= SZ_MAX; a <= fl; fl <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    at: int(a),
    count: int(m),
    format: OtValueFormatOf(z),
    floor: int(fl)
):<1> OtValueCacheRead(m)
