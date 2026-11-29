staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"

fun gpos_mark_header{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    glyphs: int
): GposMarkHeaderRead
fun gpos_mark_fields{n:nat}(count: int(n), role: GposMarkFields): Buf
fun gpos_mark_anchors{n:nat}(
    b: !BufN(n),
    s: OtSpan,
    count: int,
    floor: int,
    role: GposMarkFields,
    presence: OtAnchorPresence
): OtAnchorCacheRead
