#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
(* Vacant is only the transient placeholder of an array_exch loan; it has no header and is reported as vacant. *)
typedef GraphHeader = @{vacant=bool,header=OtLookupInfo(2)}
fun header(entry: !OtPositionGraphEntry): GraphHeader = case+ entry of
  | PositionGraphDirect(t) => let val+ OtPositionLookup(h,a,glyphs,tables)=t in @{vacant=false,header=h} end
  | PositionGraphContext(h,t) => @{vacant=false,header=h} | PositionGraphVacant() => @{vacant=true,header= @{span= @{offset=0,length=0},action=PosSingle(),
      flags= @{rtl=false,ignoreBase=false,ignoreLigature=false,ignoreMarks=false,useMarkSet=false,attachment=0},count=0,markSet=0}}
(* The kept node goes to slot r of its row; a rank outside the row is reported (false), never written. *)
fun ranking{w,o,m,i:nat | 4*(o+w) <= m; i < w}{r:int}(nodes: !BufN(m),ranks: !BufN(m),o: int(o),wd: int(w),at: int(i),r: int(r),rank: &int >> _): bool =
  if r < 0 then false else if r >= wd then false else let
    val ()=bufn_set32(ranks,o+at,r)
    val ()=bufn_set32(nodes,o+r,at)
  in rank := iadd(rank,1); true end
fun marked{n,w,o,m,i:nat | 4*(o+w) <= m; i < n}(b: !Buf,md: !GlyphMetadata,s: !GlyphStorage(n),h: OtLookupInfo(2),
  nodes: !BufN(m),ranks: !BufN(m),o: int(o),wd: int(w),at: int(i),rank: &int >> _): bool =
  if at >= wd then false else let
    val keep=glyph_metadata_allows_core(b,md,h.flags,h.markSet,glyph_storage_core(s,at))
  in if keep then ranking(nodes,ranks,o,wd,at,airlock_int(rank),rank) else let val ()=bufn_set32(ranks,o+at,~1) in true end end
fun walk{n,k,w,o,m:nat | 4*(o+w) <= m} .<k>. (left: int(k),b: !Buf,md: !GlyphMetadata,s: !GlyphStorage(n),meta: GlyphRunMeta,h: OtLookupInfo(2),
  nodes: !BufN(m),ranks: !BufN(m),o: int(o),wd: int(w),node: GlyphLink(n),rank: &int >> _): GlyphPositionStatus =
  if node < 0 then PositionReady() else if left = 0 then PositionReference()
  else case+ glyph_run_live(s,meta,node) of
  | ~GlyphNodeAbsent() => PositionReference()
  | ~GlyphNodeAt(at) => let
    val links=glyph_storage_links(s,at)
  in if marked(b,md,s,h,nodes,ranks,o,wd,at,rank) then walk(left-1,b,md,s,meta,h,nodes,ranks,o,wd,links.next,rank) else PositionReference() end
fun walked{n,w,o,m:nat | 4*(o+w) <= m}(b: !Buf,md: !GlyphMetadata,s: !GlyphStorage(n),meta: GlyphRunMeta,h: OtLookupInfo(2),
  nodes: !BufN(m),ranks: !BufN(m),o: int(o),wd: int(w),rank: &int >> _): GlyphPositionStatus = let val live=airlock_int(meta.live) in
  if live < 0 then glyph_position_live_rejected("glyph_position_lookup_graph_map_build") else case+ glyph_storage_link(s,meta.head) of
  | ~GlyphLinkEnd() => walk(live,b,md,s,meta,h,nodes,ranks,o,wd,~1,rank)
  | ~GlyphLinkAt(first) => walk(live,b,md,s,meta,h,nodes,ranks,o,wd,first,rank)
  | ~GlyphLinkBad() => PositionReference() end
(* Row index of the lookup: its row [index*w, index*w+w) lies inside the cells because index < l. *)
fun tables{n,k,i,l,w,c:nat | i <= k; k <= l} .<k-i>. (pf: MUL(l,w,c) | index: int(i),b: !Buf,t: !OtPositionGraphEntries(k,k),
  md: !GlyphMetadata,s: !GlyphStorage(n),meta: GlyphRunMeta,nodes: !BufN(4*c+4),ranks: !BufN(4*c+4),counts: !BufN(4*l+4),
  wd: int(w)): GlyphPositionStatus = let
  val+ OtPositionGraphEntries(pfe,gc | rows,k,filled)=t
in if index = k then PositionReady() else let
  var loan: OtPositionGraphEntry=PositionGraphVacant()
  val ()=array_exch_at<OtPositionGraphEntry>(!rows,i2sz(index),loan)
  val info=header(loan) val h=info.header
  val ()=array_exch_at<OtPositionGraphEntry>(!rows,i2sz(index),loan)
  val ()=ot_position_graph_entry_dispose(loan)
  var rank: int=0
  val o=glyph_position_lookup_graph_row_start(pf | index,wd)
  val status=if info.vacant then PositionReference() else walked(b,md,s,meta,h,nodes,ranks,o,wd,rank)
  val ()=bufn_set32(counts,index,rank)
in if glyph_position_ready(status) then tables(pf | index+1,b,t,md,s,meta,nodes,ranks,counts,wd) else status end end
fun built{n,k,l,w,c:nat}(pf: MUL(l,w,c) | k: int(k),b: !Buf,t: !OtPositionGraphEntries(k,k),md: !GlyphMetadata,s: !GlyphStorage(n),
  meta: GlyphRunMeta,nodes: !BufN(4*c+4),ranks: !BufN(4*c+4),counts: !BufN(4*l+4),l: int(l),wd: int(w)): GlyphPositionStatus =
  if k <= l then tables(pf | 0,b,t,md,s,meta,nodes,ranks,counts,wd) else PositionReference()
implement glyph_position_lookup_graph_map_build(b,g,m,s,meta,map) = let val+ OtPositionGraph(font,glyphs,limits,t)=g
  val+ OtPositionGraphEntries(pfe,gc | rows,k,filled)=t val+ GraphMapOf(pf | nodes,ranks,counts,active,l,w)=map
in built(pf | k,b,t,m,s,meta,nodes,ranks,counts,l,w) end
