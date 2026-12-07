#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_neighbor_types.sats"
staload "data_font/glyph/core/glyph_neighbor_work.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/glyph/position/glyph_position_filter.sats"
staload "data_font/glyph/position/glyph_position_mark_work.sats"

fun adopted{n:nat}{gm:nat}(
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection,
    node: GlyphNode(n),
    v: GlyphNeighbor
): GlyphMarkParent = let
    var vcore: GlyphCore = v.core
in
    case+ glyph_storage_node(s, v.node) of
    | @{found = false, at = _} => @{status = PositionReference(), node = ~1}
    | @{found = true, at = found} => @{
            status = PositionReady(),
            node =
                if glyph_position_is_mark(m, vcore)
                    andalso glyph_pass_selected(selection, v.core.mask)
                    andalso glyph_position_mark_affinity(s, meta, node, found)
                then
                    found
                else
                    ~1
        }
end

fun parent{nb:nat}{n:nat}{kind:int}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    domain: GposMarkMatrixDomain(kind),
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    node: GlyphNode(n),
    base: GlyphLinkId
): GlyphMarkParent =
    case+ domain of
    | MarkToBase() => @{status = PositionReady(), node = base}
    | MarkToMark() => let
            val v = glyph_neighbor_search(
                b,
                m,
                s,
                meta,
                glyph_position_mark_flags(f),
                set,
                node,
                GlyphBackward()
            )
        in
            case+ v.status of
            | NeighborFound() => adopted(m, s, meta, selection, node, v)
            | NeighborEnd() => @{status = PositionReady(), node = ~1}
            | NeighborNode() => @{status = PositionReference(), node = ~1}
            | NeighborDomain() => @{status = PositionDomain(), node = ~1}
            | NeighborReference() => @{status = PositionReference(), node = ~1}
        end

fun candidate{nb:nat}{m:nat | m <= nb}{n:nat}{kind:int}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GposMarkMatrixOf(kind, m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    c: !GlyphPositionCache(n),
    domain: GposMarkMatrixDomain(kind),
    node: GlyphNode(n),
    base: GlyphLinkId,
    core: &GlyphCore
): GlyphMarkStep =
    if glyph_position_eligible(b, metadata, f, set, selection, core) then let
        val p = parent(b, metadata, s, meta, domain, f, set, selection, node, base)
    in
        if glyph_position_ready(p.status) then
            glyph_position_mark_matrix_step(b, t, metadata, s, meta, scale, c, node, p.node)
        else
            @{status = p.status, matched = false}
    end else
        @{status = PositionReady(), matched = false}

fun next_base{nb:nat}{m:nat | m <= nb}{n:nat}{kind:int}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GposMarkMatrixOf(kind, m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    selection: GlyphSelection,
    node: GlyphLinkId,
    base: GlyphLinkId,
    core: &GlyphCore,
    previous: GlyphLink(n)
): GlyphLinkId =
    if glyph_position_is_mark(metadata, core) then
        base
    else if not(glyph_pass_selected(selection, core.mask)) then
        base
    else if glyph_position_mark_base_accept(metadata, s, core, previous)
        orelse gpos_mark_matrix_target_bound(b, t, core.glyph)
    then
        node
    else
        base

fun contribution(step: GlyphMarkStep): GlyphBit = if step.matched then 1 else 0

(* Every visited node takes at most one from the unmatched count, which starts at live and is never below the hops
   left; the match count is live - unmatched, so no counter is ever incremented. *)
fun walk
    {nb:nat}
    {m:nat | m <= nb}
    {n,live:nat}
    {kind:int}
    {k,u:nat | k <= u; u <= live}
    {gm:nat | gm <= nb}
    .<k>.
(
    live: int(live),
    left: int(k),
    b: !BufN(nb),
    t: !GposMarkMatrixOf(kind, m),
    metadata: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    scale: GlyphScale,
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection,
    c: !GlyphPositionCache(n),
    domain: GposMarkMatrixDomain(kind),
    node: GlyphLink(n),
    base: GlyphLinkId,
    unmatched: int(u)
): GlyphPositionWalk =
    if node < 0 then
        @{status = PositionReady(), matches = live - unmatched}
    else if left = 0 then
        @{status = PositionReference(), matches = 0}
    else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => @{status = PositionReference(), matches = 0}
        | @{found = true, at = at} => let
                var core: GlyphCore = glyph_storage_core(s, at)
                val links = glyph_storage_links(s, at)
                val step = candidate(
                    b,
                    t,
                    metadata,
                    s,
                    meta,
                    scale,
                    f,
                    set,
                    selection,
                    c,
                    domain,
                    at,
                    base,
                    core
                )
                val next = next_base(b, t, metadata, s, selection, node, base, core, links.previous)
            in
                if not(glyph_position_ready(step.status)) then
                    @{status = step.status, matches = 0}
                else
                    walk(
                        live,
                        left - 1,
                        b,
                        t,
                        metadata,
                        s,
                        meta,
                        scale,
                        f,
                        set,
                        selection,
                        c,
                        domain,
                        links.next,
                        next,
                        unmatched - contribution(step)
                    )
            end

implement glyph_position_mark_matrix_walk(b, t, m, s, meta, scale, f, set, selection, c) = let
    val domain = gpos_mark_matrix_domain_of(t)
    val live = meta.live
in
    case+ glyph_storage_link(s, meta.head) of
    | @{at = false, done = true, node = _} =>
        walk(live, live, b, t, m, s, meta, scale, f, set, selection, c, domain, ~1, ~1, live)
    | @{at = true, done = _, node = first} =>
        walk(live, live, b, t, m, s, meta, scale, f, set, selection, c, domain, first, ~1, live)
    | @{at = false, done = false, node = _} => @{status = PositionReference(), matches = 0}
end
