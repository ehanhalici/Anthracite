#include "data_font/text/span/font_span_internal.hats"
staload "data_text/bidi/bidi_line.sats"
staload "data_font/text/span/private/font_span_order.sats"
fun order_put{n,c:nat | 4*n <= c}(order: !BufN(c),n: int(n),at: int,value: int): bool = let val k=airlock_int(at)
in if k >= 0 then (if k < n then let val ()=bufn_set32(order,k,value) in true end else false) else false end
fun append(layout: !FontSpanLayout,seen: !Buf,index: int,state: FontSpanOrderState): FontSpanOrderState =
  if not(state.ok) then state else if ine(buf_get(seen,index),0) then state else let
    val row=font_span_part(layout,index) val+ FontSpanLayout(a,items,runs,parts,order,n,width,direction)=layout
    val ()=buf_set(seen,index,1) val stored=order_put(order,n,state.count,index)
    val placed: FontSpanPart= @{kind=row.kind,start=row.start,finish=row.finish,sourceStart=row.sourceStart,sourceEnd=row.sourceEnd,
      level=row.level,width=row.width,x=state.x}
    val ()=font_span_set_part(layout,index,placed)
  in @{count=iadd(state.count,1),x=iadd(state.x,row.width),ok=stored} end
fun visual{n:nat} .<n>. (left: int(n),layout: !FontSpanLayout,order: !BidiOrder,map: !Buf,seen: !Buf,
  index: int,state: FontSpanOrderState): FontSpanOrderState = if left = 0 then state else let
    val scalar=bidi_order_index(order,index) val row=buf_get32(map,scalar)
    val next=append(layout,seen,row,state)
  in visual(left-1,layout,order,map,seen,iadd(index,1),next) end
fun tail{n:nat} .<n>. (left: int(n),layout: !FontSpanLayout,seen: !Buf,index: int,
  state: FontSpanOrderState): FontSpanOrderState = if left = 0 then state else
  tail(left-1,layout,seen,iadd(index,1),append(layout,seen,index,state))
implement font_span_order_walk(layout,order,map,seen) =
  visual(airlock_nat(bidi_order_count(order)),layout,order,map,seen,0,@{count=0,x=0,ok=true})
implement font_span_order_tail(layout,seen,state) = let val+ FontSpanLayout(a,items,runs,rows,order,n,width,direction)=layout
in tail(n,layout,seen,0,state) end
