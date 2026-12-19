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
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"

fn read{n,o,l,f:nat | o + l <= n; o + l <= SZ_MAX; f <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    field: Int,
    floor: int(f),
    p: OtAnchorPresence
):<1> OtAnchorSlotRead = let
    val w = ot_u16_row(b, s, field)
in
    if w.ok then
        ot_anchor_slot_parse_at(b, s, w.value, floor, p)
    else
        AnchorSlotRejected(ot_error(OtBounds(), s))
end

fun fill{bn,o,l,n,i,c,f:nat | o + l <= bn; o + l <= SZ_MAX; i <= n; 4 * n <= c; f <= l} .<n-i>. (
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    fields: !BufN(c),
    floor: int(f),
    p: OtAnchorPresence,
    cache: OtAnchorCache(n, i)
):<1> OtAnchorCacheRead = let
    val count = ot_anchor_cache_count(cache)
    and index = ot_anchor_cache_filled(cache)
in
    if index = count then
        AnchorCacheAccepted(cache)
    else
        case+ read(b, s, bufn_get32(fields, index), floor, p) of
        | ~AnchorSlotRejected(e) => let
                val () = ot_anchor_cache_dispose(cache)
            in
                AnchorCacheRejected(e)
            end
        | ~AnchorSlotAccepted(v) => fill(b, s, fields, floor, p, ot_anchor_cache_append(cache, v))
end

fn build{bn,o,l,c,f:nat | o + l <= bn; o + l <= SZ_MAX; f <= l}(
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    fields: !BufN(c),
    floor: int(f),
    p: OtAnchorPresence
):<1> OtAnchorCacheRead = let
    val len = bufn_len(fields)
    val count = len / 4
in
    if not(ot_anchor_cache_capacity(count)) then
        AnchorCacheRejected(ot_error(OtCapacity(), s))
    else
        fill(b, s, fields, floor, p, ot_anchor_cache_make(count))
end

implement ot_anchor_cache_read_at{n,o,l,f}(b, s, fields, floor, p) =
    if buf_len(fields) % 4 > 0 then
        AnchorCacheRejected(ot_error(OtBounds(), s))
    else let
        val () = buf_index_var(fields)
        val read = build(b, s, fields, floor, p)
        val () = buf_unindex_var(fields)
    in
        read
    end
