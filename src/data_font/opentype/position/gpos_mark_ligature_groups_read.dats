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
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_shared.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_groups.sats"
staload "data_font/opentype/position/gpos_mark_ligature_work.sats"

(* The ligature attach table of one target: its component count, and the rows after it that the
   count and the class count name. The group the rows make is stored; the anchors of the
   components are read once every group is. *)
fun append
    {bn,n,i,o,l,so,sl:nat |
        o + l <= bn;
        o + l <= SZ_MAX;
        2 + 2 * n <= l;
        so + sl <= bn;
        so + sl <= SZ_MAX;
        2 <= sl;
        i < n
    }
    .<n-i,0>.
(
    b: !BufN(bn),
    classes: GposClasses,
    array: OtSpanAt(o, l),
    s: OtSpanAt(so, sl),
    cache: GposLigatureGroups(n, i),
    total: AnchorTotal
):<1> GposLigatureGroupsRead(n) = let
    val components = ot_u16_at(b, s, 0)
    val anchors = gpos_mark_rows(components, classes, s.length)
in
    if anchors < 0 then let
        val () = gpos_ligature_groups_dispose(cache)
    in
        LigatureGroupsRejected(ot_error(OtBounds(), s))
    end else let
        val row = gpos_ligature_group_row(s, components, anchors, total)
        val next = row.next
    in
        if not(ot_anchor_cache_capacity(next)) then let
            val () = gpos_ligature_groups_dispose(cache)
        in
            LigatureGroupsRejected(ot_error(OtCapacity(), s))
        end else
            fill(b, classes, array, gpos_ligature_groups_append(cache, row.group), next)
    end
end
and step{bn,n,i,o,l:nat | o + l <= bn; o + l <= SZ_MAX; 2 + 2 * n <= l; i < n} .<n-i,1>. (
    b: !BufN(bn),
    classes: GposClasses,
    array: OtSpanAt(o, l),
    cache: GposLigatureGroups(n, i),
    total: AnchorTotal
):<1> GposLigatureGroupsRead(n) = let
    val count = gpos_ligature_groups_count(cache)
    and index = gpos_ligature_groups_filled(cache)
    val child = ot_child_at{bn,o,l}(array, ot_u16_at(b, array, 2 + 2 * index), 2 + 2 * count)
in
    case+ child.kind of
    | ChildMissing() => let
            val () = gpos_ligature_groups_dispose(cache)
        in
            LigatureGroupsRejected(ot_error(OtBounds(), array))
        end
    | ChildInvalid() => let
            val () = gpos_ligature_groups_dispose(cache)
        in
            LigatureGroupsRejected(ot_error(OtBounds(), array))
        end
    | ChildPresent() =>
        if child.span.length < 2 then let
            val () = gpos_ligature_groups_dispose(cache)
        in
            LigatureGroupsRejected(ot_error(OtBounds(), child.span))
        end else
            append(b, classes, array, child.span, cache, total)
end
and fill{bn,n,i,o,l:nat | o + l <= bn; o + l <= SZ_MAX; 2 + 2 * n <= l; i <= n} .<n-i,2>. (
    b: !BufN(bn),
    classes: GposClasses,
    array: OtSpanAt(o, l),
    cache: GposLigatureGroups(n, i),
    total: AnchorTotal
):<1> GposLigatureGroupsRead(n) = let
    val count = gpos_ligature_groups_count(cache)
    and index = gpos_ligature_groups_filled(cache)
in
    if index = count then
        LigatureGroupsAccepted(cache, total)
    else
        step(b, classes, array, cache, total)
end

(* The rows of the array are the targets' offsets: the count fits the span (ot_rows_fit's own
   comparison, with the divisions exact), and the groups they name are read in order. *)
implement gpos_ligature_groups_read{bn,m,a,g}(b, info) = let
    val array = info.targetArray
in
    if info.targets.total <= (array.length - 2) / 2 then
        fill(b, info.classes, array, gpos_ligature_groups_make(info.targets.total), 0)
    else
        LigatureGroupsRejected(ot_error(OtBounds(), array))
end
