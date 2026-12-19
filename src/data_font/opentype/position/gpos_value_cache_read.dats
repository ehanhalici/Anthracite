#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_value_work.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"

(* The rows follow each other from the offset: the running offset of the next row is the end of
   this one, and a row that ends past the floor is the bounds error of the parse that would read it. *)
fun fill{bn,o,l,n,i,a,z,fl:nat | o + l <= bn; o + l <= SZ_MAX; i <= n; a <= fl; fl <= l} .<n-i>. (
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    at: int(a),
    format: OtValueFormatOf(z),
    floor: int(fl),
    cache: OtValueCache(n, i)
):<1> OtValueCacheRead(n) = let
    val count = ot_value_cache_count(cache)
    and index = ot_value_cache_filled(cache)
in
    if index = count then
        ValueCacheAccepted(cache)
    else if format.size <= floor - at then (
        case+ ot_value_parse_at(b, s, at, format, floor) of
        | ~ValueRejected(e) => let
                val () = ot_value_cache_dispose(cache)
            in
                ValueCacheRejected(e)
            end
        | ~ValueAccepted(v) =>
            fill(b, s, at + format.size, format, floor, ot_value_cache_append(cache, v))
    ) else let
        val () = ot_value_cache_dispose(cache)
    in
        ValueCacheRejected(ot_error(OtBounds(), s))
    end
end

(* count rows of size bytes from the offset end at or before the floor. *)
fn rows_fit{a,fl,m,z:nat | a <= fl}(
    at: int(a),
    floor: int(fl),
    count: int(m),
    size: int(z)
):<> bool =
    if size = 0 then
        true
    else
        count <= (floor - at) / size

implement ot_value_cache_read_at{n,o,l,a,fl,m,z}(b, s, at, count, format, floor) =
    if not(rows_fit(at, floor, count, format.size)) then
        ValueCacheRejected(ot_error(OtBounds(), s))
    else if not(ot_value_cache_capacity(count)) then
        ValueCacheRejected(ot_error(OtCapacity(), s))
    else
        fill(b, s, at, format, floor, ot_value_cache_make(count))
