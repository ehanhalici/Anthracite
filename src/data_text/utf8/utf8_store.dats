#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/utf8/utf8_work.sats"
(* invariant: the measuring and storing passes decode the same bytes identically *)
fun store_mismatch(): void = anth_die_void()
fun store_scalar {a,b,c,i:nat | 4*(i+1) <= a; 4*(i+1) <= b; 4*(i+1) <= c}(values: !BufN(a),starts: !BufN(b),ends: !BufN(c),index: int(i),
  item: Utf8Unit,start: int): void = let
  val ()=bufn_set32(values,index,item.cp)
  val ()=bufn_set32(starts,index,start)
in bufn_set32(ends,index,item.next) end
fun store {l,o:nat | o <= l}{a,b,c,i,n:nat | 4*(i+n) <= a; 4*(i+n) <= b; 4*(i+n) <= c} .<n>. (
  n: int(n),length: int(l),source: !Buf,offset: int(o),
  values: !BufN(a),starts: !BufN(b),ends: !BufN(c),index: int(i)): void =
  if n = 0 then (if offset = length then () else store_mismatch())
  else if offset >= length then store_mismatch()
  else let
    val item=utf8_unit_of{o}{l}(utf8_advance(source,length,offset))
    val ()=store_scalar(values,starts,ends,index,@{cp=item.cp,next=item.next,errors=item.errors},offset)
  in store(n-1,length,source,item.next,values,starts,ends,index+1) end
implement utf8_store(source,length,values,starts,ends,count) =
  store(count,airlock_nat(imax(0,length)),source,0,values,starts,ends,0)
