#include "data_font/native/shape/native_shape_internal.hats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/opentype/definition/gdef_types.sats"
(* A run list that does not end at -1 within meta.live hops, or names a node outside the run, is reported as false. *)
fun mark(kind: GdefGlyphKind): bool = case+ kind of | GlyphMark() => true
  | GlyphBase() => false | GlyphLigature() => false | GlyphComponent() => false | GlyphUnclassified() => false
fun cleared(m: !GlyphMetadata,core: GlyphCore,p: GlyphPosition): GlyphPosition = let
  val property=glyph_metadata_core_property(m,core)
in if core.ignorable then
  @{xAdvance=0,yAdvance=0,xOffset=0,yOffset=p.yOffset,attachment=p.attachment,parent=p.parent,anchorX=p.anchorX,anchorY=p.anchorY}
  else if mark(property.property.kind) then
  @{xAdvance=0,yAdvance=0,xOffset=p.xOffset,yOffset=p.yOffset,attachment=p.attachment,parent=p.parent,anchorX=p.anchorX,anchorY=p.anchorY}
  else p end
fun walk{n,k:nat} .<k>. (left: int(k),s: !GlyphStorage(n),meta: GlyphRunMeta,m: !GlyphMetadata,node: GlyphLink(n)): bool =
  if left = 0 then node < 0
  else case+ glyph_run_live(s,meta,node) of
  | ~GlyphNodeAbsent() => false
  | ~GlyphNodeAt(at) => let
    val core=glyph_storage_core(s,at) and p=glyph_storage_position(s,at) and links=glyph_storage_links(s,at)
    val ()=glyph_storage_set_position(s,at,cleared(m,core,p))
  in walk(left-1,s,meta,m,links.next) end
fun walk_live{n:nat}(s: !GlyphStorage(n),meta: GlyphRunMeta,m: !GlyphMetadata,node: GlyphLink(n)): bool = let
  val live=airlock_int(meta.live)
in if live >= 0 then walk(live,s,meta,m,node)
  else let val ()=println! ("event=native_shape_clear_advances status=rejected reason=negative_live_count")
  in false end end
fun started{n:nat}(s: !GlyphStorage(n),meta: GlyphRunMeta,m: !GlyphMetadata): bool = case+ glyph_storage_link(s,meta.head) of
  | ~GlyphLinkEnd() => walk_live(s,meta,m,~1)
  | ~GlyphLinkAt(first) => walk_live(s,meta,m,first)
  | ~GlyphLinkBad() => false
implement native_shape_clear_advances(cache,p) = let
  val+ NativeShapeCache(m,sub,pos,face,plans)=cache
  val+ ~PositionAccumulating(run,scale)=p val+ ~GlyphRun(phase,meta,s)=run
  val ok=started(s,meta,m)
in if ok then NativeShapeClearDone(PositionAccumulating(GlyphRun(phase,meta,s),scale))
  else NativeShapeClearBroken(PositionAccumulating(GlyphRun(phase,meta,s),scale)) end
