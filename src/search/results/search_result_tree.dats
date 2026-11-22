#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "search/results/search_results.sats"
(* SEARCH_RESULT_FILE_HEADER is ~1: all four bytes of the match word are 255,
   whatever the byte order. buf_byte_is is false outside the length, so a row
   past the table is not a header and no offset is trusted. *)
macdef WORD_BYTE_ALL_ONES = 255
fun word_is_all_ones(meta: !Buf,at: int): bool =
  buf_byte_is(meta,at,WORD_BYTE_ALL_ONES) andalso buf_byte_is(meta,iadd(at,1),WORD_BYTE_ALL_ONES)
  andalso buf_byte_is(meta,iadd(at,2),WORD_BYTE_ALL_ONES) andalso buf_byte_is(meta,iadd(at,3),WORD_BYTE_ALL_ONES)
implement search_row_is_header(meta,row) = ige(row,0) andalso ilt(row,idiv(buf_len(meta),imul(SEARCH_RESULT_WORDS,WORD32_BYTES)))
  andalso word_is_all_ones(meta,imul(iadd(imul(row,SEARCH_RESULT_WORDS),SEARCH_RESULT_MATCH),WORD32_BYTES))
fun walk{n:nat} .<n>. (left: int(n),meta: !Buf,collapsed: !Buf,target: int,i: int,visible: int,hidden: bool): int =
  if left = 0 then (if ilt(target,0) then visible else ~1) else let
    val header=search_row_is_header(meta,i) val skip: bool=if header then false else hidden
    val hide_children=if header then buf_byte_is(collapsed,i,1) else hidden
    val selected: bool=if skip then false else ieq(visible,target)
  in if selected then i
    else walk(left-1,meta,collapsed,target,iadd(i,1),iadd(visible,if skip then 0 else 1),hide_children) end
implement search_visible_count(meta,collapsed) = walk(airlock_nat(idiv(buf_len(meta),imul(SEARCH_RESULT_WORDS,WORD32_BYTES))),meta,collapsed,~1,0,0,false)
implement search_source_row(meta,collapsed,visible) =
  if ilt(visible,0) then ~1 else walk(airlock_nat(idiv(buf_len(meta),imul(SEARCH_RESULT_WORDS,WORD32_BYTES))),meta,collapsed,visible,0,0,false)
fun set_len_max{n,a,b:nat | a <= n; b <= n}(buf: !BufN(n),a: int(a),b: int(b)): void =
  if a > b then bufn_set_len(buf,a) else bufn_set_len(buf,b)
(* The flag byte of row r is read and flipped after the flag table grew to
   r + 1 bytes (bufn_reserve proves r < capacity). *)
implement search_toggle_group(meta,collapsed,row) = let
  val r=airlock_int(row)
in
  if r < 0 then false
  else if not(search_row_is_header(meta,row)) then false else let
    val ()=buf_index_var(collapsed)
    val length=bufn_len(collapsed)
    val ()=bufn_reserve(collapsed,r + 1)
    val flag=bufn_get(collapsed,r)
    val ()=bufn_set(collapsed,r,if ieq(flag,1) then 0 else 1)
    val ()=set_len_max(collapsed,length,r + 1)
    val ()=buf_unindex_var(collapsed)
  in true end
end
fun next_result{n:nat} .<n>. (left: int(n),meta: !Buf,row: int,direction: int,count: int): int =
  if left = 0 then ~1 else let
    val candidate=if ilt(row,0) then isub(count,1) else if ige(row,count) then 0 else row
  in if search_row_is_header(meta,candidate) then next_result(left-1,meta,iadd(candidate,direction),direction,count)
    else candidate end
implement search_next_result(meta,current,direction) = let
  val count=idiv(buf_len(meta),imul(SEARCH_RESULT_WORDS,WORD32_BYTES)) val step=if ilt(direction,0) then ~1 else 1
in next_result(airlock_nat(count),meta,iadd(current,step),step,count) end
