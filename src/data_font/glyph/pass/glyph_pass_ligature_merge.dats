#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/glyph/pass/glyph_pass_ligature_work.sats"
fun policy(kind: GlyphLigatureKind): GlyphMergeKind = case+ kind of
  | LigatureCompound() => MergeLigature() | LigatureMarks() => MergeAssociation() | LigatureBaseMarks() => MergeAssociation()
fun bound_nodes{n,c,d:nat}{k:pos | 4*k <= c; 4*k <= d}(s: !GlyphStorage(n),meta: GlyphRunMeta,nodes: !BufN(c),weights: !BufN(d),
  count: int(k),kind: GlyphLigatureKind): bool = case+ kind of
  | LigatureCompound() => glyph_ligature_bind(s,meta,nodes,weights,count)
  | LigatureMarks() => true | LigatureBaseMarks() => true
implement glyph_ligature_merge(s,meta,nodes,weights,count,glyph,kind) =
  if count = 1 then let val node=bufn_get32(nodes,0) val old=glyph_storage_core(s,node)
    val ()=glyph_storage_set_core(s,node,glyph_run_new_glyph(old,glyph))
  in @{status=GlyphPassApplied(),meta=meta} end else let
    val bound=bound_nodes(s,meta,nodes,weights,count,kind)
  in if not(bound) then @{status=GlyphPassReference(),meta=meta}
    else if not(glyph_run_cluster_merge(s,meta,nodes,count)) then @{status=GlyphPassReference(),meta=meta}
    else @{status=GlyphPassApplied(),meta=glyph_run_merge_counted(s,meta,nodes,weights,count,glyph,policy(kind))} end
