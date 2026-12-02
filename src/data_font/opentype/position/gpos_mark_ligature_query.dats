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
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_shared.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature.sats"
staload "data_font/opentype/position/gpos_mark_ligature_groups.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"

fun missing(): GposMarkLigatureView =
    @{
        matched = false,
        mark = ot_anchor_missing(),
        target = ot_anchor_missing(),
        markClass = 0,
        components = 0
    }

(* The anchor row is start+component*classes+class: component and class are read from the font at
   query time, so the one run-time check is this row against the target cache; a miss is a visible no-match. *)
fun attached{a,t,i:nat | i < a}(
    marks: !OtAnchorCache(a, a),
    targets: !OtAnchorCache(t, t),
    mark: int(i),
    class: int,
    components: int,
    row0: int
): GposMarkLigatureView = let
    val row = airlock_int(row0)
in
    if row < 0 then
        missing()
    else if row >= ot_anchor_cache_count(targets) then
        missing()
    else let
        val c = ot_anchor_cache_get(targets, row)
        val found =
            case+ c.kind of
            | AnchorMissing() => false
            | AnchorPresent() => true
    in
        @{
            matched = found,
            mark = ot_anchor_cache_get(marks, mark),
            target = c,
            markClass = class,
            components = components
        }
    end
end

fun class_unbound(): GposMarkLigatureView = let
    val () = println!("event=gpos_mark_ligature status=rejected reason=mark_record_outside_image")
in
    missing()
end

(* The mark's record lies inside the mark array (its type), and the array lies in the first m
   bytes of the image it was parsed from: read with fewer, it is a logged no-match. *)
fun slots{m,a,g,t,i,j:nat | i < a; j < g}{nb:nat}(
    b: !BufN(nb),
    info: GposMarkInfoOf(m, a, g),
    marks: !OtAnchorCache(a, a),
    groups: !GposLigatureGroups(g, g),
    targets: !OtAnchorCache(t, t),
    mark: int(i),
    target: int(j),
    component: int
): GposMarkLigatureView = let
    val group = gpos_ligature_groups_get(groups, target)
    val array = info.markArray
    val len = bufn_len(b)
in
    if ilt(component, 0) orelse ige(component, group.components) then
        missing()
    else if info.image <= len then let
        val class = ot_u16_at(b, array, arith_add(2, arith_mul(4, mark)))
    in
        attached(
            marks,
            targets,
            mark,
            class,
            group.components,
            iadd(group.start, iadd(imul(component, info.classes), class))
        )
    end else
        class_unbound()
end

implement gpos_mark_ligature_query_n(b, table, mark, target, component) = let
    val+ GposMarkLigature(info, marks, groups, targets) = table
    val s = ot_coverage_slot_n(b, info.marks, mark)
in
    if s.found then let
        val t = ot_coverage_slot_n(b, info.targets, target)
    in
        if t.found then
            slots(b, info, marks, groups, targets, s.at, t.at, component)
        else
            missing()
    end else
        missing()
end

implement gpos_mark_ligature_query(b, table, mark, target, component) = let
    val () = buf_index_borrow(b)
    val r = gpos_mark_ligature_query_n(b, table, mark, target, component)
    val () = buf_unindex_borrow(b)
in
    r
end

implement gpos_mark_ligature_dispose(table) = let
    val+ ~GposMarkLigature(info, marks, groups, targets) = table
    val () = ot_anchor_cache_dispose(marks)
    and () = ot_anchor_cache_dispose(targets)
in
    gpos_ligature_groups_dispose(groups)
end

implement gpos_mark_ligature_glyphs(table) = let
    val+ GposMarkLigature(info, marks, groups, targets) = table
in
    info.glyphs
end

implement gpos_mark_ligature_components_n(b, table, target) = let
    val+ GposMarkLigature(info, marks, groups, targets) = table
    val j = ot_coverage_slot_n(b, info.targets, target)
in
    if j.found then let
        val g = gpos_ligature_groups_get(groups, j.at)
    in
        g.components
    end else
        0
end
