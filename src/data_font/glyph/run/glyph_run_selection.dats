#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
fun walk {n,c,k,i,r:nat | 4*k <= c; i <= k} .<r>. (remaining: int(r),s: !GlyphStorage(n),nodes: !BufN(c),count: int(k),
  cursor: int,index: int(i),components: int): GlyphEditStatus =
  if index = count then GlyphUpdated() else if ilt(cursor,0) then GlyphOrder()
  else if remaining = 0 then GlyphOrder() else let
    val target=bufn_get32(nodes,index)
    val links=glyph_storage_links(s,cursor)
  in if ine(cursor,target) then walk(remaining-1,s,nodes,count,links.next,index,components) else let
    val core=glyph_storage_core(s,cursor)
    val weight=case+ core.association of | Unassociated() => 1 | LigatureMark() => 1
      | LigatureOwner() => core.components | LigatureForward() => 1
  in if igt(weight,isub(MAX_REC_FUEL,components)) then GlyphOverflow()
    else walk(remaining-1,s,nodes,count,links.next,index+1,iadd(components,weight)) end end
implement glyph_run_selection(s,meta,nodes,count) =
  if count < 1 then GlyphNode() else if igt(count,meta.live) then GlyphNode() else let val first=bufn_get32(nodes,0)
  in if not(glyph_run_node(s,meta,first)) then GlyphNode() else walk(airlock_nat(iadd(meta.used,1)),s,nodes,count,first,0,0) end
