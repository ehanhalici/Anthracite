#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/position/gpos_mark_matrix.sats"
staload "data_font/opentype/position/gpos_mark_ligature.sats"

fn accepted{nb:nat}{m:nat | m <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    p: !OtPositionPayloadOf(m),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    core: &GlyphCore,
    previous: GlyphLink(n)
):<1> bool =
    case+ p of
    | PositionPayloadBase(t) =>
        glyph_position_mark_base_accept(m, s, core, previous)
            orelse gpos_mark_matrix_target_bound(b, t, core.glyph)
    | PositionPayloadLigature(t) =>
        not(core.multiplied)
            orelse ieq(core.component, 0)
            orelse igt(gpos_mark_ligature_components_bound(b, t, core.glyph), 0)
    | PositionPayloadVacant() => false
    | PositionPayloadSingle(t) => false
    | PositionPayloadPair(t) => false
    | PositionPayloadCursive(t) => false
    | PositionPayloadMark(t) => false

fun walk{nb:nat}{m:nat | m <= nb}{n,r:nat}{gm:nat | gm <= nb} .<r>. (
    left: int(r),
    b: !BufN(nb),
    p: !OtPositionPayloadOf(m),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    node: GlyphLink(n),
    parents: !GlyphPositionParents(n),
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphMarkParent =
    if node < 0 then
        @{status = PositionReady(), node = ~1}
    else if left = 0 then
        @{status = PositionReference(), node = ~1}
    else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => @{status = PositionReference(), node = ~1}
        | @{found = true, at = at} => let
                val steps = remaining
            in
                if steps <= 0 then
                    @{status = PositionCapacity(), node = ~1}
                else let
                    val () = remaining := steps - 1
                    var core: GlyphCore = glyph_storage_core(s, at)
                    val links = glyph_storage_links(s, at)
                in
                    if accepted(b, p, m, s, core, links.previous) then
                        @{status = PositionReady(), node = node}
                    else
                        walk(
                            left - 1,
                            b,
                            p,
                            m,
                            s,
                            meta,
                            glyph_position_parents_get(parents, at),
                            parents,
                            remaining
                        )
                end
            end

fn required{m:nat}(p: !OtPositionPayloadOf(m)):<> bool =
    case+ p of
    | PositionPayloadBase(t) => true
    | PositionPayloadLigature(t) => true
    | PositionPayloadVacant() => false
    | PositionPayloadSingle(t) => false
    | PositionPayloadPair(t) => false
    | PositionPayloadCursive(t) => false
    | PositionPayloadMark(t) => false

implement glyph_position_lookup_graph_parent(b, p, m, s, meta, node, parents, remaining) =
    if not(required(p)) then
        @{status = PositionReady(), node = ~1}
    else let
        val live = meta.live
    in
        walk(live, b, p, m, s, meta, glyph_position_parents_get(parents, node), parents, remaining)
    end
