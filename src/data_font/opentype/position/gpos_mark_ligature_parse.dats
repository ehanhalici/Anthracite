#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
#include "foundation/nat_ix.hats"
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
staload "data_font/opentype/position/gpos_mark_ligature_work.sats"

fun marks{bn,m,a,g:nat | m <= bn}(
    b: !BufN(bn),
    info: GposMarkInfoOf(m, a, g),
    groups: GposLigatureGroups(g, g),
    count: int
): GposMarkLigatureBoundRead(m) = let
    val array = info.markArray
in
    case+ gpos_mark_anchors{bn,m,a}(b, array, info.marks.total) of
    | ~AnchorCacheRejected(e) => let
            val () = gpos_ligature_groups_dispose(groups)
        in
            MarkLigatureBoundRejected(e)
        end
    | ~AnchorCacheAccepted(cache) =>
        (* One check at parse: the mark rows are exactly the mark coverage's glyphs. *)
        if ot_anchor_cache_count(cache) = info.marks.total then (
            case+ nat_ix(count) of
            | ~Some_vt(n) => gpos_ligature_anchors(b, info, cache, groups, n)
            | ~None_vt() => let
                    val () = println!(
                        "event=gpos_mark_ligature status=rejected reason=negative_anchor_count"
                    )
                    val () = ot_anchor_cache_dispose(cache)
                    and () = gpos_ligature_groups_dispose(groups)
                in
                    MarkLigatureBoundRejected(ot_error(OtBounds(), info.targetArray))
                end
        ) else let
            val () = ot_anchor_cache_dispose(cache)
            and () = gpos_ligature_groups_dispose(groups)
        in
            MarkLigatureBoundRejected(ot_error(OtReference(), array))
        end
end

fun groups{bn,m,a,g:nat | m <= bn}(
    b: !BufN(bn),
    info: GposMarkInfoOf(m, a, g)
): GposMarkLigatureBoundRead(m) =
    case+ gpos_ligature_groups_read{bn,m,a,g}(b, info) of
    | ~LigatureGroupsRejected(e) => MarkLigatureBoundRejected(e)
    | ~LigatureGroupsAccepted(cache, count) => marks(b, info, cache, count)

fun parse_at{n,m,o,l:nat | m <= n; o + l <= m; m <= SZ_MAX}(
    b: !BufN(n),
    image: int(m),
    s: OtSpanAt(o, l),
    glyphs: int
): GposMarkLigatureBoundRead(m) =
    case+ gpos_mark_header(b, image, s, glyphs) of
    | ~MarkHeaderRejected(e) => MarkLigatureBoundRejected(e)
    | ~MarkHeaderAccepted(info) => groups(b, info)

implement gpos_mark_ligature_parse_bound{nb}(b, s0, glyphs) = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        parse_at(b, bufn_capacity(b), s, glyphs)
    else
        MarkLigatureBoundRejected(ot_error(OtBounds(), s0))
end
