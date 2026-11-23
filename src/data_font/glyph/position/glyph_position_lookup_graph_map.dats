#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
primplement glyph_position_lookup_graph_row_fits{r,l,w,o,c}(a,b) = let
  prval a1=mul_add_const{1}(a)
  prval [e:int] rest=mul_istot{l-r-1,w}()
  prval ()=mul_nat_nat_nat(rest)
  prval whole=mul_distribute2(a1,rest)
  prval ()=mul_isfun(whole,b)
in () end
(* No lookups and no nodes: every access is reported as outside the map. *)
fun empty(): GlyphPositionLookupGraphMap = let prval pf=mul_make{0,0}()
in GraphMapOf(pf | bufn_make(4),bufn_make(4),bufn_make(4),bufn_make(4),0,0) end
(* The cell count must be the product, so a capacity the caller computed differently is rejected as an empty map. *)
fun sized{l,w:nat}(lookups: int(l),used: int(w),cells: int): GlyphPositionLookupGraphMap = let
  prval pf=mul_make{l,w}()
  prval ()=mul_nat_nat_nat(pf)
  val product=lookups*used
in if ieq(cells,airlock_int0(product)) then
  GraphMapOf(pf | bufn_make(4*product+4),bufn_make(4*product+4),bufn_make(4*lookups+4),bufn_make(4*product+4),lookups,used)
  else empty() end
implement glyph_position_lookup_graph_map_make(lookups,used,cells) =
  let val l=airlock_int(lookups) and u=airlock_int(used) in
  if l < 0 then let val ()=println! ("event=glyph_position_lookup_graph_map status=rejected reason=negative_lookup_count") in empty() end
  else if u < 0 then let val ()=println! ("event=glyph_position_lookup_graph_map status=rejected reason=negative_used_count") in empty() end
  else sized(l,u,cells) end
implement glyph_position_lookup_graph_map_dispose(map) = let val+ ~GraphMapOf(pf | nodes,ranks,counts,active,l,w)=map
in bufn_free(nodes); bufn_free(ranks); bufn_free(counts); bufn_free(active) end
implement glyph_position_lookup_graph_row_start{k,l,w,c}(pf | k,w) = let
  prval pk=mul_make{k,w}()
  prval ()=mul_nat_nat_nat(pk)
  prval ()=glyph_position_lookup_graph_row_fits(pk,pf)
in k*w end
fun sequenced{w,o,m:nat}{r,n,s:int | 0 <= r; r < n; n <= w; 4*(o+w) <= m}(nodes: !BufN(m),o: int(o),w: int(w),r: int(r),n: int(n),s: int(s)): int =
  if s < 0 then ~1 else if s >= n-r then ~1 else bufn_get32(nodes,o+r+s)
fun counted{w,o,m:nat}{r,n:int | 0 <= r; r < w; 4*(o+w) <= m}(nodes: !BufN(m),o: int(o),w: int(w),r: int(r),n: int(n),sequence: int): int =
  if n <= r then ~1 else if n > w then ~1 else sequenced(nodes,o,w,r,n,airlock_int(sequence))
fun ranked{w,o,m,q:nat}{k,r:int | 0 <= k; 4*k+4 <= q; 4*(o+w) <= m}(nodes: !BufN(m),counts: !BufN(q),o: int(o),k: int(k),w: int(w),r: int(r),sequence: int): int =
  if r < 0 then ~1 else if r >= w then ~1 else counted(nodes,o,w,r,airlock_int(bufn_get32(counts,k)),sequence)
fun placed{w,o,m,q:nat}{k,n:int | 0 <= k; 4*k+4 <= q; 0 <= n; n < w; 4*(o+w) <= m}(nodes: !BufN(m),ranks: !BufN(m),counts: !BufN(q),
  o: int(o),k: int(k),w: int(w),n: int(n),sequence: int): int =
  ranked(nodes,counts,o,k,w,airlock_int(bufn_get32(ranks,o+n)),sequence)
fun noded{l,w,c:nat}{k,n:int | 0 <= k; k < l}(pf: MUL(l,w,c) | nodes: !BufN(4*c+4),ranks: !BufN(4*c+4),counts: !BufN(4*l+4),
  k: int(k),w: int(w),n: int(n),sequence: int): int =
  if n < 0 then ~1 else if n >= w then ~1 else placed(nodes,ranks,counts,glyph_position_lookup_graph_row_start(pf | k,w),k,w,n,sequence)
fun looked{l,w,c:nat}{k:int}(pf: MUL(l,w,c) | nodes: !BufN(4*c+4),ranks: !BufN(4*c+4),counts: !BufN(4*l+4),
  l: int(l),k: int(k),w: int(w),node: int,sequence: int): int =
  if k < 0 then ~1 else if k >= l then ~1 else noded(pf | nodes,ranks,counts,k,w,airlock_int(node),sequence)
implement glyph_position_lookup_graph_map_node(map,lookup,node,sequence) = let
  val+ GraphMapOf(pf | nodes,ranks,counts,active,l,w)=map
  val found=airlock_int(looked(pf | nodes,ranks,counts,l,airlock_int(lookup),w,node,sequence))
in if found >= ~1 then found
  else let val ()=println! ("event=glyph_position_lookup_graph_map status=rejected reason=node_below_absent")
    in ~1 end end
(* The cell of (lookup,node), or ~1 when either is outside the map. *)
fun celled{l,w,c:nat}{k,n:int | 0 <= k; k < l}(pf: MUL(l,w,c) | w: int(w),k: int(k),n: int(n)): [i:int | i >= ~1; i < c] int(i) =
  if n < 0 then ~1 else if n >= w then ~1 else glyph_position_lookup_graph_row_start(pf | k,w)+n
fun cell{l,w,c:nat}{k:int}(pf: MUL(l,w,c) | l: int(l),w: int(w),k: int(k),node: int): [i:int | i >= ~1; i < c] int(i) =
  if k < 0 then ~1 else if k >= l then ~1 else celled(pf | w,k,airlock_int(node))
implement glyph_position_lookup_graph_map_enter(map,lookup,node) = let
  val+ GraphMapOf(pf | nodes,ranks,counts,active,l,w)=map val i=cell(pf | l,w,airlock_int(lookup),node)
in if i < 0 then false else if ine(bufn_get32(active,i),0) then false else let val ()=bufn_set32(active,i,1) in true end end
implement glyph_position_lookup_graph_map_leave(map,lookup,node) = let
  val+ GraphMapOf(pf | nodes,ranks,counts,active,l,w)=map val i=cell(pf | l,w,airlock_int(lookup),node)
in if i < 0 then false else let val ()=bufn_set32(active,i,0) in true end end
