#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/document/doc_anchor.sats"
macdef ANCHOR_INDEX_HEADER_WORDS = 1
macdef ANCHOR_ENTRY_WORDS = 6
macdef ANCHOR_KIND = 0
macdef ANCHOR_LABEL_START = 1
macdef ANCHOR_LABEL_FINISH = 2
macdef ANCHOR_TARGET_START = 3
macdef ANCHOR_TARGET_FINISH = 4
macdef ANCHOR_MARKER = 5
macdef ANCHOR_BLOCK = 0
macdef ANCHOR_HEADING = 1
typedef AnchorEntry = @{kind=int,labelStart=int,labelFinish=int,target=AnchorTarget}
typedef ParagraphRun = @{parent=int,start=int,finish=int,line=int}
fun whitespace(byte: int): bool = ieq(byte,CHAR_SPACE) orelse ieq(byte,CHAR_TAB) orelse ieq(byte,CHAR_LF) orelse ieq(byte,CHAR_CR)
fun id_byte(byte: int): bool = (ige(byte,CHAR_LOWER_A) andalso ile(byte,CHAR_LOWER_Z))
  orelse (ige(byte,CHAR_UPPER_A) andalso ile(byte,CHAR_UPPER_Z))
  orelse (ige(byte,CHAR_ZERO) andalso ile(byte,CHAR_NINE)) orelse ieq(byte,CHAR_MINUS)
fun trim_end{n:nat} .<n>. (left: int(n),d: !Doc,start: int,finish: int): int =
  if finish <= start then start else if left = 0 then finish
  else if whitespace(doc_byte(d,isub(finish,1))) then trim_end(left-1,d,start,isub(finish,1)) else finish
fun label_start{n:nat} .<n>. (left: int(n),d: !Doc,start: int,finish: int): int =
  if finish <= start then start else if left = 0 then finish
  else if id_byte(doc_byte(d,isub(finish,1))) then label_start(left-1,d,start,isub(finish,1)) else finish
fun line_marker(d: !Doc,start: int,finish: int): @(int,int) = let
  val endpos=trim_end(airlock_nat(imax(0,isub(finish,start))),d,start,finish)
  val label=label_start(airlock_nat(imax(0,isub(endpos,start))),d,start,endpos)
  val marker=isub(label,1)
  val valid=igt(endpos,label) andalso ige(marker,start) andalso ieq(doc_byte(d,marker),CHAR_CARET)
    andalso (ieq(marker,start) orelse whitespace(doc_byte(d,isub(marker,1))))
in @(if valid then marker else ~1,endpos) end
fun block_rank(kind: NodeKind): int =
  if is_kind(kind,KLi) then 3 else if is_kind(kind,KPara) then 2
  else if is_kind(kind,KQuote) orelse is_kind(kind,KCallout) orelse is_kind(kind,KTable) orelse is_kind(kind,KCode) then 1 else 0
(* The owner stack holds node words; its top word index comes from the length
   (data), so it is proven once per access against the capacity (airlock_word
   aborts when out of range, as the checked accessor did). *)
fun stack_word(stack: &Buf >> _,w: int): int = let
  val () = buf_index_var(stack)
  val word = airlock_word(w,bufn_capacity(stack))
  val v = bufn_get32(stack,word)
  val () = buf_unindex_var(stack)
in v end
fun stack_trim{n:nat} .<n>. (left: int(n),d: !Doc,stack: &Buf >> _,point: int): void =
  if left = 0 then () else let val length=buf_len(stack)
  in if ieq(length,0) then () else let val node=stack_word(stack,isub(idiv(length,WORD32_BYTES),1))
    in if ile(doc_node_end(d,node),point) then let val ()=buf_set_len(stack,isub(length,WORD32_BYTES))
      in stack_trim(left-1,d,stack,point) end else () end end
fun stack_put{c:nat}(stack: !BufN(c),node: int,w: int): void =
  bufn_set32(stack,airlock_word(w,bufn_capacity(stack)),node)
fun stack_push(stack: &Buf >> _,node: int): void = let val length=buf_len(stack)
  val ()=buf_ensure(stack,iadd(length,WORD32_BYTES)) val ()=buf_index_var(stack)
  val ()=stack_put(stack,node,idiv(length,WORD32_BYTES)) val ()=buf_unindex_var(stack)
in buf_set_len(stack,iadd(length,WORD32_BYTES)) end
fun paragraph_extend(d: !Doc,node: int,run: &ParagraphRun >> _): void =
  if not(is_kind(doc_node_kind(d,node),KPara)) then () else let
    val start=doc_node_start(d,node) val finish=doc_node_end(d,node)
    val parent=doc_node_parent(d,node) val line=doc_line_of(d,start)
    val connected=ieq(parent,run.parent) andalso ieq(line,iadd(run.line,1))
  in run := @{parent=parent,start=if connected then run.start else start,finish=finish,line=doc_line_of(d,imax(start,isub(finish,1)))} end
(* left = nodes not yet visited (nnodes - cursor); each step consumes one. *)
fun owner_advance{n:nat} .<n>. (left: int(n),d: !Doc,stack: &Buf >> _,cursor: &int >> _,point: int,run: &ParagraphRun >> _): void =
  if left = 0 then () else if ige(cursor,doc_nnodes(d)) then ()
  else if igt(doc_node_start(d,cursor),point) then () else let
    val node=cursor val ()=cursor := iadd(cursor,1)
    val ()=stack_trim(airlock_nat(idiv(buf_len(stack),WORD32_BYTES)),d,stack,doc_node_start(d,node))
    val ()=if igt(block_rank(doc_node_kind(d,node)),0) then stack_push(stack,node) else ()
    val ()=paragraph_extend(d,node,run)
  in owner_advance(left-1,d,stack,cursor,point,run) end
(* Walk the n stack words: word i < n is proven (4*n <= c is checked once in
   owner_choose_open). *)
fun owner_choose{c,n:nat | 4*n <= c}{i:nat | i <= n} .<n-i>. (d: !Doc,stack: !BufN(c),count: int(n),marker: int,i: int(i),best: int,rank: int): int =
  if i >= count then best else let val node=bufn_get32(stack,i) val kind=doc_node_kind(d,node)
    val candidate=block_rank(kind)
  in if is_kind(kind,KCode) andalso ilt(marker,doc_node_end(d,node)) then ~2
    else owner_choose(d,stack,count,marker,i+1,if ige(candidate,rank) then node else best,imax(rank,candidate)) end
(* Guards the Buf invariant buf_len <= buf_cap: the stack holds len/4 words, so 4*count <= capacity.
   Buf hides len and cap from the types, so this stays a run-time check. *)
fun owner_choose_overflow(): int = anth_die_int()
fun owner_choose_checked{c:nat}(d: !Doc,stack: !BufN(c),count: int,marker: int): int = let
  val n=airlock_nat(count)
in if bufn_capacity(stack) >= 4*n then owner_choose(d,stack,n,marker,0,~1,0) else owner_choose_overflow() end
fun owner_choose_open(d: !Doc,stack: &Buf >> _,marker: int): int = let
  val count=idiv(buf_len(stack),WORD32_BYTES)
  val ()=buf_index_var(stack)
  val node=owner_choose_checked(d,stack,count,marker)
  val ()=buf_unindex_var(stack)
in node end
fun block_target(d: !Doc,stack: &Buf >> _,cursor: &int >> _,start: int,marker: int,finish: int,run: &ParagraphRun >> _): AnchorTarget = let
  val content=trim_end(airlock_nat(imax(0,isub(marker,start))),d,start,marker)
  val point=if igt(content,start) then marker else isub(trim_end(airlock_nat(imax(0,start)),d,0,start),1)
  val ()=owner_advance(airlock_nat(imax(0,isub(doc_nnodes(d),cursor))),d,stack,cursor,point,run)
  val ()=stack_trim(airlock_nat(idiv(buf_len(stack),WORD32_BYTES)),d,stack,point)
  val node=owner_choose_open(d,stack,marker)
  val fallback=if ige(point,0) then doc_line_start(d,doc_line_of(d,point)) else start
  val paragraph=ige(node,0) andalso is_kind(doc_node_kind(d,node),KPara)
in @{found=ine(node,~2),start=if paragraph then run.start else if ige(node,0) then doc_node_start(d,node) else fallback,
  finish=if ige(node,0) then doc_node_end(d,node) else finish,marker=marker} end
(* Entry words at..at+5 (6 words = 24 bytes); capacity c holds them. *)
fun put_entry{c,a:nat | 4*a + 24 <= c}(index: !BufN(c),at: int(a),entry: AnchorEntry): void = let
  val ()=bufn_set32(index,at+ANCHOR_KIND,entry.kind)
  val ()=bufn_set32(index,at+ANCHOR_LABEL_START,entry.labelStart)
  val ()=bufn_set32(index,at+ANCHOR_LABEL_FINISH,entry.labelFinish)
  val ()=bufn_set32(index,at+ANCHOR_TARGET_START,entry.target.start)
  val ()=bufn_set32(index,at+ANCHOR_TARGET_FINISH,entry.target.finish)
in bufn_set32(index,at+ANCHOR_MARKER,entry.target.marker) end
(* Guards buf_ensure: append_entry reserves 24 bytes at the end just before indexing, so
   capacity >= 4*at + 24. Buf hides the capacity from the types, so this stays a run-time check. *)
fun put_entry_overflow(): void = anth_die_void()
fun put_entry_checked{c,a:nat}(index: !BufN(c),at: int(a),entry: AnchorEntry): void =
  if bufn_capacity(index) >= 4*at + 24 then put_entry(index,at,entry) else put_entry_overflow()
fun append_entry(index: &Buf >> _,entry: AnchorEntry): void = let
  val length=buf_len(index) val at=idiv(length,WORD32_BYTES)
  val ()=buf_ensure(index,iadd(length,imul(ANCHOR_ENTRY_WORDS,WORD32_BYTES)))
  val ()=buf_index_var(index)
  val ()=put_entry_checked(index,airlock_nat(at),entry)
  val ()=buf_unindex_var(index)
in buf_set_len(index,iadd(length,imul(ANCHOR_ENTRY_WORDS,WORD32_BYTES))) end
fun block_entries{n:nat} .<n>. (left: int(n),d: !Doc,index: &Buf >> _,stack: &Buf >> _,cursor: &int >> _,line: int,run: &ParagraphRun >> _): void =
  if left = 0 then () else let
    val start=doc_line_start(d,line)
    val finish=if ilt(iadd(line,1),doc_nlines(d)) then doc_line_start(d,iadd(line,1)) else doc_len(d)
    val (marker,labelFinish)=line_marker(d,start,finish)
    val ()=if ige(marker,0) then let val target=block_target(d,stack,cursor,start,marker,finish,run)
      in if target.found then append_entry(index,@{kind=ANCHOR_BLOCK,labelStart=iadd(marker,1),labelFinish=labelFinish,target=target}) else () end else ()
  in block_entries(left-1,d,index,stack,cursor,iadd(line,1),run) end
fun heading_entries{n:nat} .<n>. (left: int(n),d: !Doc,index: &Buf >> _,i: int): void =
  if left = 0 then () else let
    val ()=if is_heading(doc_node_kind(d,i)) then let
      val start=doc_node_cstart(d,i) val finish=doc_node_cend(d,i)
      val target: AnchorTarget= @{found=true,start=doc_node_start(d,i),finish=imax(doc_node_end(d,i),doc_node_fold_end(d,i)),marker=doc_node_start(d,i)}
    in append_entry(index,@{kind=ANCHOR_HEADING,labelStart=start,labelFinish=trim_end(airlock_nat(imax(0,isub(finish,start))),d,start,finish),target=target}) end else ()
  in heading_entries(left-1,d,index,iadd(i,1)) end
fun index_prepare(d: !Doc,index: &Buf >> _): void =
  if igt(buf_len(index),0) then () else let
    val ()=buf_ensure(index,imul(ANCHOR_INDEX_HEADER_WORDS,WORD32_BYTES))
    val ()=buf_set_len(index,imul(ANCHOR_INDEX_HEADER_WORDS,WORD32_BYTES))
    var stack=buf_make(0) var cursor: int=0
    var run: ParagraphRun= @{parent= ~2,start=0,finish=0,line= ~2}
    val ()=block_entries(airlock_nat(doc_nlines(d)),d,index,stack,cursor,0,run)
    val ()=buf_free(stack)
  in heading_entries(airlock_nat(doc_nnodes(d)),d,index,0) end
fun label_equal{n:nat} .<n>. (left: int(n),d: !Doc,anchor: !Buf,source: int,query: int): bool =
  if left = 0 then true else ieq(doc_byte(d,source),buf_get(anchor,query))
    andalso label_equal(left-1,d,anchor,iadd(source,1),iadd(query,1))
(* Entry e of count: words 1+6e..6+6e (header word first); 4*(1+6*count) <= c is
   checked once in index_find_open, so every entry word is proven. *)
fun entry_word{c,n:nat | 4*(1+6*n) <= c}{e:nat | e < n}{f:nat | f < 6}(
  index: !BufN(c),count: int(n),e: int(e),field: int(f)): int = bufn_get32(index,1+6*e+field)
fun index_find{c,n:nat | 4*(1+6*n) <= c}{e:nat | e <= n} .<n-e>. (d: !Doc,index: !BufN(c),count: int(n),anchor: !Buf,offset: int,kind: int,e: int(e)): AnchorTarget =
  if e >= count then @{found=false,start=0,finish=0,marker=0} else let
    val start=entry_word(index,count,e,ANCHOR_LABEL_START) val finish=entry_word(index,count,e,ANCHOR_LABEL_FINISH)
    val matches=ieq(entry_word(index,count,e,ANCHOR_KIND),kind) andalso ieq(isub(finish,start),isub(buf_len(anchor),offset))
      andalso label_equal(airlock_nat(imax(0,isub(finish,start))),d,anchor,start,offset)
  in if matches then @{found=true,start=entry_word(index,count,e,ANCHOR_TARGET_START),finish=entry_word(index,count,e,ANCHOR_TARGET_FINISH),marker=entry_word(index,count,e,ANCHOR_MARKER)}
    else index_find(d,index,count,anchor,offset,kind,e+1) end
(* An index whose capacity cannot hold its entry count has no entries to match: not found. *)
fun index_find_overflow(): AnchorTarget = @{found=false,start=0,finish=0,marker=0}
fun index_find_checked{c:nat}(d: !Doc,index: !BufN(c),count: int,anchor: !Buf,offset: int,kind: int): AnchorTarget = let
  val n=airlock_nat(count)
in if bufn_capacity(index) >= 4*(1+6*n) then index_find(d,index,n,anchor,offset,kind,0) else index_find_overflow() end
fun index_find_open(d: !Doc,index: &Buf >> _,anchor: !Buf,offset: int,kind: int): AnchorTarget = let
  val count=idiv(isub(idiv(buf_len(index),WORD32_BYTES),ANCHOR_INDEX_HEADER_WORDS),ANCHOR_ENTRY_WORDS)
  val ()=buf_index_var(index)
  val target=index_find_checked(d,index,count,anchor,offset,kind)
  val ()=buf_unindex_var(index)
in target end
implement doc_resolve_anchor(d,anchor) =
  if ieq(buf_len(anchor),0) then @{found=true,start=0,finish=doc_len(d),marker=0} else let
    var index=doc_anchor_index_take(d) val ()=index_prepare(d,index)
    val block=ieq(buf_get(anchor,0),CHAR_CARET)
    val target=index_find_open(d,index,anchor,if block then 1 else 0,if block then ANCHOR_BLOCK else ANCHOR_HEADING)
    val ()=doc_anchor_index_put(d,index)
  in target end
