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

fun complete{m,a,g,t,i:nat | i <= t}(
    info: GposMarkInfoOf(m, a, g),
    marks: OtAnchorCache(a, a),
    groups: GposLigatureGroups(g, g),
    cache: OtAnchorCache(t, i)
): GposMarkLigatureBoundRead(m) =
    if ot_anchor_cache_filled(cache) = ot_anchor_cache_count(cache) then
        MarkLigatureBoundAccepted(GposMarkLigatureAt(info, marks, groups, cache))
    else let
        val () = ot_anchor_cache_dispose(marks)
        and () = ot_anchor_cache_dispose(cache)
        val () = gpos_ligature_groups_dispose(groups)
    in
        MarkLigatureBoundRejected(ot_error(OtReference(), info.targetArray))
    end

(* The groups are the targets' (at most a uint16): the next index is below the count. *)
fun fill{bn,m,a,g,i:nat | m <= bn; g <= 65535; i <= g}{t,j:nat | j <= t} .<g-i>. (
    index: int(i),
    b: !BufN(bn),
    info: &GposMarkInfoOf(m, a, g),
    marks: OtAnchorCache(a, a),
    groups: GposLigatureGroups(g, g),
    cache: OtAnchorCache(t, j)
): GposMarkLigatureBoundRead(m) =
    if index = gpos_ligature_groups_count(groups) then
        complete(info, marks, groups, cache)
    else let
        val group = gpos_ligature_groups_get(groups, index)
    in
        case+ gpos_ligature_group_anchors(b, group, info.classes, cache) of
        | ~LigatureAnchorsRejected(e) => let
                val () = ot_anchor_cache_dispose(marks)
                val () = gpos_ligature_groups_dispose(groups)
            in
                MarkLigatureBoundRejected(e)
            end
        | ~LigatureAnchorsPartial(next) => fill(index + 1, b, info, marks, groups, next)
    end

implement gpos_ligature_anchors{bn,m,a,g,t}(b, info, marks, groups, count) = let
    val array = info.targetArray (* unpacked: its type states g <= 65535 *)
    var held: GposMarkInfoOf(m, a, g) = info
in
    fill(0, b, held, marks, groups, ot_anchor_cache_make(count))
end
