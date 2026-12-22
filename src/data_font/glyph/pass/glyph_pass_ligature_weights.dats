#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/glyph/pass/glyph_pass_ligature_work.sats"

fun components(core: &GlyphCore):<!ntm> GlyphComponents =
    case+ core.association of
    | LigatureOwner() => core.components
    | Unassociated() => 1
    | LigatureMark() => 1
    | LigatureForward() => 1

fn weight{gm:nat}(m: !GlyphMetadataOf(gm), core: &GlyphCore, i: Nat):<1> GlyphComponents =
    if i = 0 then
        components(core)
    else let
        val p = glyph_metadata_core_property_of(m, core)
    in
        case+ p.property.kind of
        | GlyphMark() => 0
        | GlyphBase() => components(core)
        | GlyphLigature() => components(core)
        | GlyphComponent() => components(core)
        | GlyphUnclassified() => components(core)
    end

(* The entry of the step with left entries still to weigh is k - left. *)
fun walk{n,c,d,k,l:nat | 4 * k <= c; k <= d; l <= k}{gm:nat} .<l>. (
    left: int(l),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    count: int(k)
):<1> bool =
    if left = 0 then
        true
    else let
        val i = count - left
    in
        case+ glyph_storage_node(s, bufn_get32(nodes, i)) of
        | @{found = false, at = _} => false
        | @{found = true, at = at} => let
                var core: GlyphCore = glyph_storage_core(s, at)
                val () = arrayptr_set_at<GlyphComponents>(weights, i2sz(i), weight(m, core, i))
            in
                walk(left - 1, m, s, nodes, weights, count)
            end
    end

implement glyph_ligature_weights(m, s, nodes, count, weights) =
    walk(count, m, s, nodes, weights, count)
