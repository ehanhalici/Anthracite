#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/run/glyph_run_work.sats"

typedef MergeSummary = @{
    start = Nat,
    limit = Nat,
    cluster = Nat,
    components = GlyphComponents,
    tail = GlyphLinkId,
    ignorable = bool
}

fn forward(core: GlyphCore, owner: Nat, component: GlyphComponents):<> GlyphCore =
    @{
        glyph = core.glyph,
        scalar = core.scalar,
        sourceStart = core.sourceStart,
        sourceEnd = core.sourceEnd,
        cluster = core.cluster,
        mask = core.mask,
        association = LigatureForward(),
        ligature = owner,
        component = component,
        components = core.components,
        multiplied = core.multiplied,
        unicodeKind = core.unicodeKind,
        ignorable = core.ignorable
    }

fn remove{n:nat}(
    s: !GlyphStorage(n),
    node: GlyphNode(n),
    owner: Nat,
    component: GlyphComponents
):<!wrt> void = let
    val links = glyph_storage_links(s, node)
    and core = glyph_storage_core(s, node)
    val () = glyph_run_next(s, links.previous, links.next)
    and () = glyph_run_previous(s, links.next, links.previous)
    val () = glyph_storage_set_links(
        s,
        node,
        @{life = GlyphRemoved(), previous = links.previous, next = links.next}
    )
in
    glyph_storage_set_core(s, node, forward(core, owner, component))
end

(* The node table was proven live and ordered by glyph_run_selection; an id outside the run is still reported (false).
   The entry of the step with remaining entries still to merge is k - remaining (the owner, entry 0, is merged into). *)
fun merge{n,c,d,k,r:nat | 4 * k <= c; 4 * k <= d; r + 1 <= k} .<r>. (
    remaining: int(r),
    s: !GlyphStorage(n),
    nodes: !BufN(c),
    count: int(k),
    weights: !BufN(d),
    owner: Nat,
    summary: MergeSummary
):<1> @(bool, MergeSummary) =
    if remaining = 0 then
        @(true, summary)
    else
        case+ glyph_storage_node(s, bufn_get32(nodes, count - remaining)) of
        | @{found = false, at = _} => @(false, summary)
        | @{found = true, at = node} => let
                val core = glyph_storage_core(s, node)
                val links = glyph_storage_links(s, node)
                val tail =
                    if ieq(summary.tail, node) then
                        links.previous
                    else
                        summary.tail
                val () = remove(s, node, owner, summary.components)
            in
                merge(
                    remaining - 1,
                    s,
                    nodes,
                    count,
                    weights,
                    owner,
                    @{
                        start =
                            if summary.start < core.sourceStart then
                                summary.start
                            else
                                core.sourceStart,
                        limit =
                            if summary.limit > core.sourceEnd then
                                summary.limit
                            else
                                core.sourceEnd,
                        cluster =
                            if summary.cluster < core.cluster then
                                summary.cluster
                            else
                                core.cluster,
                        components = glyph_components_sum(
                            summary.components,
                            glyph_components_of(bufn_get32(weights, count - remaining))
                        ),
                        tail = tail,
                        ignorable = summary.ignorable andalso core.ignorable
                    }
                )
            end

fn owner_core(
    old: GlyphCore,
    glyph: natLte(65535),
    owner: Nat,
    summary: MergeSummary,
    kind: GlyphMergeKind
):<> GlyphCore = let
    val core: GlyphCore = @{
        glyph = glyph,
        scalar = old.scalar,
        sourceStart = summary.start,
        sourceEnd = summary.limit,
        cluster = summary.cluster,
        mask = old.mask,
        association = old.association,
        ligature = old.ligature,
        component = old.component,
        components = old.components,
        multiplied = old.multiplied,
        unicodeKind = old.unicodeKind,
        ignorable = summary.ignorable
    }
in
    case+ kind of
    | MergeAssociation() => core
    | MergeLigature() => @{
            glyph = glyph,
            scalar = old.scalar,
            sourceStart = summary.start,
            sourceEnd = summary.limit,
            cluster = summary.cluster,
            mask = old.mask,
            association = LigatureOwner(),
            ligature = owner,
            component = 0,
            components = summary.components,
            multiplied = old.multiplied,
            unicodeKind = GlyphLigature(),
            ignorable = false
        }
end

(* The merge removes count-1 live nodes: a run that holds fewer is not the run the node ids came from. *)
fn merged_meta{k:pos}(
    meta: GlyphRunMeta,
    summary: MergeSummary,
    count: int(k),
    kind: GlyphMergeKind
):<> GlyphMetaOutcome = let
    val added: Sz =
        case+ kind of
        | MergeAssociation() => 0
        | MergeLigature() => 1
    val live: Nat = meta.live
in
    if live < count - 1 then
        MetaRejected()
    else
        MetaUpdated(@{
            used = meta.used,
            live = live - (count - 1),
            head = meta.head,
            tail = summary.tail,
            font = meta.font,
            glyphs = meta.glyphs,
            sourceLength = meta.sourceLength,
            nextLigature = glyph_count_sum(meta.nextLigature, added),
            properties = meta.properties
        })
end

fn finish{n,c,d,k:nat | 4 * k <= c; 4 * k <= d; 1 <= k}(
    s: !GlyphStorage(n),
    meta: GlyphRunMeta,
    nodes: !BufN(c),
    weights: !BufN(d),
    count: int(k),
    glyph: natLte(65535),
    kind: GlyphMergeKind,
    owner: GlyphNode(n)
):<1> GlyphMetaOutcome = let
    val old = glyph_storage_core(s, owner)
    val done = merge(
        count - 1,
        s,
        nodes,
        count,
        weights,
        owner,
        @{
            start = old.sourceStart,
            limit = old.sourceEnd,
            cluster = old.cluster,
            components = glyph_components_of(bufn_get32(weights, 0)),
            tail = meta.tail,
            ignorable = old.ignorable
        }
    )
in
    if not(done.0) then
        MetaRejected()
    else let
        val () = glyph_storage_set_core(s, owner, owner_core(old, glyph, owner, done.1, kind))
    in
        merged_meta(meta, done.1, count, kind)
    end
end

implement glyph_run_merge_counted(s, meta, nodes, weights, count, glyph, kind) =
    case+ glyph_storage_node(s, bufn_get32(nodes, 0)) of
    | @{found = false, at = _} => MetaRejected()
    | @{found = true, at = owner} => finish(s, meta, nodes, weights, count, glyph, kind, owner)

(* The entry of the step with left entries still to weigh is k - left. *)
fun weights{n,c,d,k,l:nat | 4 * k <= c; 4 * k <= d; l <= k} .<l>. (
    left: int(l),
    s: !GlyphStorage(n),
    nodes: !BufN(c),
    values: !BufN(d),
    count: int(k)
):<!wrt> bool =
    if left = 0 then
        true
    else let
        val i = count - left
    in
        case+ glyph_storage_node(s, bufn_get32(nodes, i)) of
        | @{found = false, at = _} => false
        | @{found = true, at = node} => let
                val core = glyph_storage_core(s, node)
                val () = bufn_set32(values, i, glyph_component_weight(core))
            in
                weights(left - 1, s, nodes, values, count)
            end
    end

fn weighed{n,c,d:nat}{k:pos | 4 * k <= c; 4 * k <= d}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !BufN(c),
    values: !BufN(d),
    count: int(k),
    glyph: natLte(65535)
):<1> GlyphMetaOutcome =
    if weights(count, s, nodes, values, count) then
        glyph_run_merge_counted(s, meta, nodes, values, count, glyph, MergeLigature())
    else
        MetaRejected()

implement glyph_run_merge(s, meta, nodes, count, glyph) = let
    val values = bufn_make(4 * count)
    val updated = weighed(s, meta, nodes, values, count, glyph)
    val () = bufn_free(values)
in
    updated
end
