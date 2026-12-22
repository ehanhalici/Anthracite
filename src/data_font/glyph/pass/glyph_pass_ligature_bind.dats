#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/glyph/pass/glyph_pass_ligature_work.sats"

(* The component of the mark inside its own ligature: the one after its old component, at most the weight. *)
fn first_component(a: GlyphAssociationView, weight: GlyphComponents):<> GlyphComponents =
    if a.found then
        min(a.component + 1, weight)
    else
        weight

(* The bound nodes were collected from this list in order (glyph_run_selection); a walk that does not meet all of them is reported as false. *)
fn bound{n:nat}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    node: GlyphNode(n),
    owner: Nat,
    offset: GlyphComponents,
    weight: GlyphComponents
):<1> void = let
    val core = glyph_storage_core(s, node)
    val a = glyph_run_association(s, meta, node)
    val component = first_component(a, weight)
    val updated: GlyphCore = @{
        glyph = core.glyph,
        scalar = core.scalar,
        sourceStart = core.sourceStart,
        sourceEnd = core.sourceEnd,
        cluster = core.cluster,
        mask = core.mask,
        association = LigatureMark(),
        ligature = owner,
        component = glyph_components_of(offset + component - 1),
        components = 1,
        multiplied = core.multiplied,
        unicodeKind = core.unicodeKind,
        ignorable = core.ignorable
    }
in
    glyph_storage_set_core(s, node, updated)
end

(* The table entry of the step with e entries still to meet is k - e (the owner, entry 0, is bound first). *)
fun walk{n,c,d,k,r,e:nat | 4 * k <= c; k <= d; e <= k} .<r>. (
    left: int(r),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    count: int(k),
    owner: Nat,
    node: GlyphLink(n),
    entries: int(e),
    offset: GlyphComponents,
    weight: GlyphComponents
):<1> bool =
    if entries = 0 then
        true
    else if left = 0 then
        false
    else if node < 0 then
        false
    else let
        val links = glyph_storage_links(s, node)
    in
        if node = bufn_get32(nodes, count - entries) then
            walk(
                left - 1,
                s,
                meta,
                nodes,
                weights,
                count,
                owner,
                links.next,
                entries - 1,
                glyph_components_sum(offset, weight),
                arrayptr_get_at<GlyphComponents>(weights, i2sz(count - entries))
            )
        else let
            val () = bound(s, meta, node, owner, offset, weight)
        in
            walk(
                left - 1,
                s,
                meta,
                nodes,
                weights,
                count,
                owner,
                links.next,
                entries,
                offset,
                weight
            )
        end
    end

implement glyph_ligature_bind(s, meta, nodes, weights, count) = let
    val first = bufn_get32(nodes, 0)
    and weight = arrayptr_get_at<GlyphComponents>(weights, i2sz(0))
in
    case+ glyph_storage_node(s, first) of
    | @{found = false, at = _} => false
    | @{found = true, at = at} => let
            val links = glyph_storage_links(s, at)
            val live = meta.live
        in
            walk(live, s, meta, nodes, weights, count, at, links.next, count - 1, 0, weight)
        end
end
