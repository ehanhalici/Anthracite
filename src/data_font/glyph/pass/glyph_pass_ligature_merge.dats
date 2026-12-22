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

(* A match of one node: the first word of the node table. *)
fn single{n,c:nat | 4 <= c}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !BufN(c),
    glyph: natLte(65535)
):<!wrt> GlyphLigatureMerge =
    case+ glyph_storage_node(s, bufn_get32(nodes, 0)) of
    | @{found = false, at = _} => @{status = GlyphPassReference(), meta = meta}
    | @{found = true, at = at} => let
            var old: GlyphCore = glyph_storage_core(s, at)
            val () = glyph_storage_set_core(s, at, glyph_run_new_glyph(old, glyph))
        in
            @{status = GlyphPassApplied(), meta = meta}
        end

fn merged{n,c,d:nat}{k:pos | 4 * k <= c; k <= d}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    count: int(k),
    glyph: natLte(65535),
    kind: GlyphMergeKind
):<1> GlyphLigatureMerge =
    if not(glyph_run_cluster_merge(s, meta, nodes, count)) then
        @{status = GlyphPassReference(), meta = meta}
    else
        case+ glyph_run_merge_counted(s, meta, nodes, weights, count, glyph, kind) of
        | ~MetaUpdated(updated) => @{status = GlyphPassApplied(), meta = updated}
        | ~MetaRejected() => @{status = GlyphPassReference(), meta = meta}

fn compound{n,c,d:nat}{k:pos | 4 * k <= c; k <= d}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    nodes: !BufN(c),
    weights: !arrayptr(GlyphComponents, d),
    count: int(k),
    glyph: natLte(65535)
):<1> GlyphLigatureMerge =
    if glyph_ligature_bind(s, meta, nodes, weights, count) then
        merged(s, meta, nodes, weights, count, glyph, MergeLigature())
    else
        @{status = GlyphPassReference(), meta = meta}

implement glyph_ligature_merge(s, meta, nodes, weights, count, glyph, kind) =
    if count = 1 then
        single(s, meta, nodes, glyph)
    else
        case+ kind of
        | LigatureCompound() => compound(s, meta, nodes, weights, count, glyph)
        | LigatureMarks() => merged(s, meta, nodes, weights, count, glyph, MergeAssociation())
        | LigatureBaseMarks() => merged(s, meta, nodes, weights, count, glyph, MergeAssociation())
        | LigatureUnread() => @{status = GlyphPassReference(), meta = meta}
