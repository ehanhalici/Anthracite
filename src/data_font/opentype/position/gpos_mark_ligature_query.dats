#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
#include "foundation/saturating.hats"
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
fun attached{a,t,i:nat | i < a}{r:int}(
    marks: !OtAnchorCache(a, a),
    targets: !OtAnchorCache(t, t),
    mark: int(i),
    class: int,
    components: int,
    row: int(r)
): GposMarkLigatureView =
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

(* start+component*classes+class: the component is below the group's (a uint16), so the sum is
   exact in 64 bits; it is held to the int range, where a row past it is past every cache: a miss. *)
fn anchor_row{s:int}{k,c:nat | k <= 65535; c <= 65535}{v:nat | v <= 65535}(
    start: int(s),
    component: int(k),
    classes: int(c),
    class: int(v)
):<> I32 = let
    prval pf = mul_make{k,c}()
    prval () = arith_mul_nat_bound{65535,65535}(pf)
    val within = llint_mul(g1int2int_int_llint(component), g1int2int_int_llint(classes))
in
    i32_clamped(llint_add(llint_add(llint_of_any_int(start), within), g1int2int_int_llint(class)))
end

(* The mark's record lies inside the mark array (its type), and the array lies in the first m bytes
   of the image the table was bound to: a proven read of any image of at least m bytes. *)
implement gpos_mark_ligature_query_bound{nb,m}(b, table, mark, target, component) = let
    val+ GposMarkLigatureAt(info, marks, groups, targets) = table
    val s = ot_coverage_slot_bound{nb,m}(b, info.marks, mark)
in
    if not(s.found) then
        missing()
    else let
        val t = ot_coverage_slot_bound{nb,m}(b, info.targets, target)
    in
        if t.found then let
            val group = gpos_ligature_groups_get(groups, t.at)
            val k = int_of_llint(llint_of_any_int(component))
            val components = group.components
        in
            if k < 0 then
                missing()
            else if k >= components then
                missing()
            else let
                val array = info.markArray
                val class = ot_u16_at(b, array, arith_add(2, arith_mul(4, s.at)))
            in
                attached(
                    marks,
                    targets,
                    s.at,
                    class,
                    components,
                    anchor_row(group.start, k, info.classes, class)
                )
            end
        end else
            missing()
    end
end

implement gpos_mark_ligature_dispose_of(table) = let
    val+ ~GposMarkLigatureAt(info, marks, groups, targets) = table
    val () = ot_anchor_cache_dispose(marks)
    and () = ot_anchor_cache_dispose(targets)
in
    gpos_ligature_groups_dispose(groups)
end

implement gpos_mark_ligature_components_bound{nb,m}(b, table, target) = let
    val+ GposMarkLigatureAt(info, marks, groups, targets) = table
    val j = ot_coverage_slot_bound{nb,m}(b, info.targets, target)
in
    if j.found then let
        val g = gpos_ligature_groups_get(groups, j.at)
    in
        g.components
    end else
        0
end
