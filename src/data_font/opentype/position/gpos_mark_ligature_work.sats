staload "mem.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"

fun gpos_ligature_group_anchors{bn,n,i:nat | i <= n}(
    b: !BufN(bn),
    group: GposLigatureGroup,
    classes: int,
    cache: OtAnchorCache(n, i)
): GposLigatureAnchorPartial(n)
fun gpos_ligature_anchors{bn,a,g,t:nat}(
    b: !BufN(bn),
    info: &GposMarkInfoOf(a, g),
    marks: OtAnchorCache(a, a),
    groups: GposLigatureGroups(g, g),
    count: int(t)
): GposMarkLigatureRead
