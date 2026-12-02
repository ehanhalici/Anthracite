staload "mem.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"

fun gpos_ligature_groups_make{n:nat}(count: int(n)): GposLigatureGroups(n, 0)
fun gpos_ligature_groups_count{n,i:nat}(groups: !GposLigatureGroups(n, i)): int(n)
fun gpos_ligature_groups_filled{n,i:nat}(groups: !GposLigatureGroups(n, i)): int(i)
fun gpos_ligature_groups_append{n,i:nat | i < n}(
    groups: GposLigatureGroups(n, i),
    value: GposLigatureGroup
): GposLigatureGroups(n, i + 1)
fun gpos_ligature_groups_get{n,i:nat | i < n}(
    groups: !GposLigatureGroups(n, n),
    index: int(i)
): GposLigatureGroup
fun gpos_ligature_groups_dispose{n,i:nat}(groups: GposLigatureGroups(n, i)): void
fun gpos_ligature_groups_read{bn,m,a,g:nat | m <= bn}(
    b: !BufN(bn),
    info: GposMarkInfoOf(m, a, g)
): GposLigatureGroupsRead(g)
