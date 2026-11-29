#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"

fun read{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    field: int,
    floor: int,
    p: OtAnchorPresence
): OtAnchorSlotRead = let
    val w = ot_u16_row(b, s, field)
in
    if w.ok then
        ot_anchor_slot_parse_n(b, s, w.value, floor, p)
    else
        AnchorSlotRejected(ot_error(OtBounds(), s))
end

fun fill{bn,o,l,n,i,c:nat | o + l <= bn; i <= n; 4 * n <= c} .<n-i>. (
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    fields: !BufN(c),
    floor: int,
    p: OtAnchorPresence,
    cache: OtAnchorCache(n, i)
): OtAnchorCacheRead = let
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

fun build{bn,o,l,c:nat | o + l <= bn}(
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    fields: !BufN(c),
    floor: int,
    p: OtAnchorPresence
): OtAnchorCacheRead = let
    val len = bufn_len(fields)
    val count = len / 4
in
    if not(ot_anchor_cache_capacity(count)) then
        AnchorCacheRejected(ot_error(OtCapacity(), s))
    else
        fill(b, s, fields, floor, p, ot_anchor_cache_make(count))
end

implement ot_anchor_cache_read_n{n,o,l}(b, s, fields, floor, p) =
    if ine(imod(buf_len(fields), 4), 0) orelse ilt(floor, 0) orelse igt(floor, s.length) then
        AnchorCacheRejected(ot_error(OtBounds(), s))
    else let
        val () = buf_index_var(fields)
        val read = build(b, s, fields, floor, p)
        val () = buf_unindex_var(fields)
    in
        read
    end
