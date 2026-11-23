#include "data_font/text/span/font_span_internal.hats"
staload "data_font/text/span/private/font_span_partition.sats"
staload "data_font/native/text/native_text_items_work.sats"
(* The cut table covers the scalars 0 .. L-1 (L <= c), written once by the marks.
   Every walk below carries its remaining length, so each read is a proven offset. *)
fun measure{n,i,c,t:nat | i+n <= c} .<n>. (left: int(n),cuts: !BufN(c),index: int(i),total: int(t)): [r:nat | r <= t+n] int(r) =
  if left = 0 then total
  else if ine(bufn_get(cuts,index),0) then measure(left-1,cuts,index+1,total+1)
  else measure(left-1,cuts,index+1,total)
fun finish{n,i,c:nat | i+n <= c} .<n>. (left: int(n),cuts: !BufN(c),index: int(i)): [j:nat | i <= j; j <= i+n] int(j) =
  if left = 0 then index else if ine(bufn_get(cuts,index),0) then index else finish(left-1,cuts,index+1)
(* Item row r starts at scalar s; the next cut lies in s+1 .. L, so the stop is past the start.
   A start that is not below the limit is a broken partition, reported as false. *)
fun fill{k,n,r,s,L,c:nat | s <= L; L <= c} .<k>. (left: int(k),a: !NativeTextAnalysis,cuts: !BufN(c),
  items: !NativeTextItemsOf(n),start: int(s),limit: int(L),row: int(r)): bool =
  if left = 0 then true else if row >= native_text_items_count(items) then false
  else if start >= limit then false else let
    val stop=finish(limit-start-1,cuts,start+1)
    val @(read,item)=native_text_item_read(a,start,stop)
  in if not(read) then false else let val ()=native_text_items_set(items,row,item)
    in fill(left-1,a,cuts,items,stop,limit,row+1) end end
fun allocated{L,c:nat | L <= c}(a: !NativeTextAnalysis,cuts: !BufN(c),limit: int(L),count: int): NativeItemsRead = let
  val n=airlock_nat(count) val empty: NativeTextItem= @{start=0,finish=0,sourceStart=0,sourceEnd=0,level=0,script= @{code=SCRIPT_UNKNOWN}}
  val items=NativeTextItems(arrayptr_make_elt<NativeTextItem>(i2sz(n),empty),n)
in if fill(n,a,cuts,items,0,limit,0) then NativeItemsAccepted(items)
  else let val ()=native_text_items_dispose(items) in NativeItemsRejected(ItemsAdvance()) end end
fun marked_items{L,c:nat | L <= c}(marked: bool,a: !NativeTextAnalysis,cuts: !BufN(c),limit: int(L)): NativeItemsRead =
  if marked then allocated(a,cuts,limit,measure(limit,cuts,0,0)) else NativeItemsRejected(ItemsAdvance())
(* A table of at least n bytes (one spare byte for an empty analysis), zeroed by the allocator. *)
fun cut_table{n:nat}(n: int(n)): [c:nat | n <= c] BufN(c) = if n = 0 then bufn_make(1) else bufn_make(n)
implement font_span_items_make(f,assets,a) = let
  val size=airlock_nat(native_text_analysis_count(a)) val cuts=cut_table(size)
  val marked=font_span_partition_mark(f,assets,a,cuts)
  val result=marked_items(marked,a,cuts,size)
  val ()=bufn_free(cuts)
in result end
