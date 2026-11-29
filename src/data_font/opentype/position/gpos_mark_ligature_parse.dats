#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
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

fun marks{bn,a,g:nat}(
    b: !BufN(bn),
    info: &GposMarkInfoOf(a, g),
    groups: GposLigatureGroups(g, g),
    count: int
): GposMarkLigatureRead =
    case+ gpos_mark_anchors(
        b,
        info.markArray,
        info.markCount,
        iadd(2, imul(info.markCount, 4)),
        MarkRecordFields(),
        AnchorRequired()
    ) of
    | ~AnchorCacheRejected(e) => let
            val () = gpos_ligature_groups_dispose(groups)
        in
            MarkLigatureRejected(e)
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
                    MarkLigatureRejected(ot_error(OtBounds(), info.targetArray))
                end
        ) else let
            val () = ot_anchor_cache_dispose(cache)
            and () = gpos_ligature_groups_dispose(groups)
        in
            MarkLigatureRejected(ot_error(OtReference(), info.markArray))
        end

fun groups{bn,a,g:nat}(b: !BufN(bn), info: &GposMarkInfoOf(a, g)): GposMarkLigatureRead =
    case+ gpos_ligature_groups_read(b, info) of
    | ~LigatureGroupsRejected(e) => MarkLigatureRejected(e)
    | ~LigatureGroupsAccepted(cache, count) => marks(b, info, cache, count)

implement gpos_mark_ligature_parse_n{n,o,l}(b, s, glyphs) =
    case+ gpos_mark_header(b, s, glyphs) of
    | ~MarkHeaderRejected(e) => MarkLigatureRejected(e)
    | ~MarkHeaderAccepted(info) => let
            var i2: GposMarkInfo = info
        in
            groups(b, i2)
        end

fun parse_bound{n:nat}(b: !BufN(n), s0: OtSpan, glyphs: int): GposMarkLigatureRead = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        gpos_mark_ligature_parse_n(b, s, glyphs)
    else
        MarkLigatureRejected(ot_error(OtBounds(), s0))
end

implement gpos_mark_ligature_parse(b, s, glyphs) = parse_bound(b, s, glyphs)
