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
staload "data_font/opentype/position/gpos_mark_ligature_groups.sats"

fun append{bn,a,n,i,so,sl:nat | so + sl <= bn; 2 <= sl; i < n} .<n-i,0>. (
    b: !BufN(bn),
    info: &GposMarkInfoOf(a, n),
    s: OtSpanAt(so, sl),
    cache: GposLigatureGroups(n, i),
    total: int
): GposLigatureGroupsRead(n) = let
    val components = ot_u16n(b, s, 0)
    val stride = imul(info.classes, 2)
in
    if not(ot_rows_fit(s, 2, components, stride)) then let
        val () = gpos_ligature_groups_dispose(cache)
    in
        LigatureGroupsRejected(ot_error(OtBounds(), s))
    end else let
        val count = imul(components, info.classes)
        and floor = iadd(2, imul(components, stride))
        val next = iadd(total, count)
    in
        if not(ot_anchor_cache_capacity(next)) then let
            val () = gpos_ligature_groups_dispose(cache)
        in
            LigatureGroupsRejected(ot_error(OtCapacity(), s))
        end else let
            val group: GposLigatureGroup = @{
                span = s,
                components = components,
                start = total,
                floor = floor
            }
        in
            fill(b, info, gpos_ligature_groups_append(cache, group), next)
        end
    end
end
and step{bn,a,n,i,o,l:nat | o + l <= bn; i < n} .<n-i,1>. (
    b: !BufN(bn),
    info: &GposMarkInfoOf(a, n),
    s: OtSpanAt(o, l),
    cache: GposLigatureGroups(n, i),
    total: int
): GposLigatureGroupsRead(n) = let
    val count = gpos_ligature_groups_count(cache)
    and index = gpos_ligature_groups_filled(cache)
    val w = ot_u16_row(b, s, iadd(2, imul(index, 2)))
    val child = ot_child_dyn{bn,o,l}(s, w.value, iadd(2, imul(count, 2)))
in
    if not(w.ok) then let
        val () = gpos_ligature_groups_dispose(cache)
    in
        LigatureGroupsRejected(ot_error(OtBounds(), s))
    end else
        case+ child.kind of
        | ChildMissing() => let
                val () = gpos_ligature_groups_dispose(cache)
            in
                LigatureGroupsRejected(ot_error(OtBounds(), s))
            end
        | ChildInvalid() => let
                val () = gpos_ligature_groups_dispose(cache)
            in
                LigatureGroupsRejected(ot_error(OtBounds(), s))
            end
        | ChildPresent() =>
            if child.span.length < 2 then let
                val () = gpos_ligature_groups_dispose(cache)
            in
                LigatureGroupsRejected(ot_error(OtBounds(), child.span))
            end else
                append(b, info, child.span, cache, total)
end
and fill{bn,a,n,i:nat | i <= n} .<n-i,2>. (
    b: !BufN(bn),
    info: &GposMarkInfoOf(a, n),
    cache: GposLigatureGroups(n, i),
    total: int
): GposLigatureGroupsRead(n) = let
    val count = gpos_ligature_groups_count(cache)
    and index = gpos_ligature_groups_filled(cache)
    val s0 = info.targetArray
    val s = ot_span_lift(s0)
in
    if index = count then
        LigatureGroupsAccepted(cache, total)
    else if ot_span_in(bufn_len(b), s) then
        step(b, info, s, cache, total)
    else let
        val () = gpos_ligature_groups_dispose(cache)
    in
        LigatureGroupsRejected(ot_error(OtBounds(), s0))
    end
end

implement gpos_ligature_groups_read{bn,a,g}(b, info) =
    if not(ot_rows_fit(info.targetArray, 2, info.targetCount, 2)) then
        LigatureGroupsRejected(ot_error(OtBounds(), info.targetArray))
    else
        fill(b, info, gpos_ligature_groups_make(info.targets.total), 0)
