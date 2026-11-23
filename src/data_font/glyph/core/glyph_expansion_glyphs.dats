#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequences.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_expansion_types.sats"
staload "data_font/glyph/core/glyph_expansion_work.sats"
fun insert{n,k,r,i,u:nat | i+r <= k; u+k-1 <= n; 1 <= i} .<r>. (left: int(r),s: !GlyphStorage(n),core: GlyphCore,start: int(u),
  previous: GlyphLink(n),next: GlyphLink(n),b: !Buf,view: GsubSequenceViewOf(k),index: int(i),count: int(k)): GlyphLink(n) =
  if left = 0 then previous else let
    val node=start+(index-1)
    val ()=glyph_run_initial(s,node,glyph_run_multiple_core(core,gsub_sequence_glyph(b,view,index),index,view.count),previous,next)
    val ()=glyph_run_next(s,previous,node)
  in insert(left-1,s,core,start,node,next,b,view,index+1,count) end
fun apply{n,u,k:nat | u+k-1 <= n; 1 <= k}(s: !GlyphStorage(n),meta: GlyphRunMeta,at: GlyphNode(n),node: int,
  b: !Buf,view: GsubSequenceViewOf(k),used: int(u),count: int(k)): GlyphMetaOutcome = let
  val core=glyph_storage_core(s,at) and links=glyph_storage_links(s,at)
  val last=insert(count-1,s,core,used,at,links.next,b,view,1,count)
  val ()=glyph_run_previous(s,links.next,last)
  val ()=glyph_storage_set_core(s,at,glyph_run_multiple_core(core,gsub_sequence_glyph(b,view,0),0,view.count))
in MetaUpdated(glyph_run_expansion_meta(meta,node,last,isub(view.count,1))) end
fun fitted{n:nat}(s: !GlyphStorage(n),meta: GlyphRunMeta,at: GlyphNode(n),node: int,b: !Buf,view: GsubSequenceView): GlyphMetaOutcome = let
  val v=view and used=airlock_int(meta.used)
  val count=v.count
in if used < 0 then let val ()=println! ("event=glyph_expansion status=rejected reason=negative_used") in MetaRejected() end
  else if count < 1 then MetaRejected() else if used + count - 1 > glyph_storage_count(s) then MetaRejected()
  else apply(s,meta,at,node,b,v,used,count) end
implement glyph_expansion_replace(s,meta,node,b,view) = case+ glyph_storage_node(s,node) of
  | ~GlyphNodeAbsent() => MetaRejected() | ~GlyphNodeAt(at) => fitted(s,meta,at,node,b,view)
