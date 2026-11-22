#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_ast/layout/visual_rows.sats"
implement visual_rows_dispose(rows) = let val+ ~VisualRows(text,map,lines,data,n,key,plans)=rows
  val ()=visual_plans_dispose(plans)
  val ()=buf_free(text) val ()=buf_free(map) val ()=buf_free(lines)
in buf_free(data) end
fun projection(a: VisualProjection,b: VisualProjection): bool = case+ a of
  | VisualSource() => (case+ b of | VisualSource() => true | VisualRendered() => false)
  | VisualRendered() => (case+ b of | VisualSource() => false | VisualRendered() => true)
(* Faces load lazily while shaping. Rows built while a face was not loaded yet
   never needed it (shaping would have loaded it), so a later load of that face
   keeps them valid; any other face change does not. *)
fun same_face(font: int,generation: int,current: int,current_generation: int): bool =
  ilt(font,0) orelse (ieq(font,current) andalso ieq(generation,current_generation))
implement visual_key_context_matches(a,k) = ieq(a.width,k.width) andalso ieq(a.px,k.px)
  andalso ieq(a.sourceStart,k.sourceStart) andalso ieq(a.sourceFinish,k.sourceFinish)
  andalso ieq(a.rawStart,k.rawStart) andalso ieq(a.rawFinish,k.rawFinish)
  andalso ieq(a.height,k.height) andalso ieq(a.ascent,k.ascent)
  andalso same_face(a.primary,a.primaryGeneration,k.primary,k.primaryGeneration)
  andalso same_face(a.fallback,a.fallbackGeneration,k.fallback,k.fallbackGeneration)
  andalso projection(a.projection,k.projection)
implement visual_rows_matches(rows,k) = let val+ VisualRows(t,m,l,d,n,a,plans)=rows
in ieq(a.version,k.version) andalso visual_key_context_matches(a,k) end
(* The four Bufs of VisualRows are plain owners shared with the wrap/paint
   modules, so each accessor opens a local BufN view of the ones it touches
   (val+ @VisualRows unfolds the fields as variables; buf_index_var /
   buf_unindex_var switch them in place). Row records (VISUAL_ROW_WORDS words)
   cross airlock_word once per record; the word indices inside a record are then
   proven from that single check. *)
fun row_word{c,b:nat | 4*b + 36 <= c}{f:nat | f < 9}(d: !BufN(c), b: int(b), f: int(f)): int =
  bufn_get32(d, b + f)
fun row_read_at{c,b:nat | 4*b + 36 <= c}(d: !BufN(c), b: int(b)): VisualRow =
  @{start=row_word(d,b,0),finish=row_word(d,b,1),width=row_word(d,b,2),line=row_word(d,b,3),
  ordinal=row_word(d,b,4),px=row_word(d,b,5),height=row_word(d,b,6),ascent=row_word(d,b,7),
  top=row_word(d,b,8)}
(* Row i of n: the data table is first given the capacity of its n records as a
   static index (bufn_reserve is a no-op while the owner invariant holds), so the
   one check on the caller's row index (airlock_below against n) proves all nine
   words of the record. *)
fun row_read{c,n:nat | 36*n <= c}(d: !BufN(c), n: int(n), i: int): VisualRow = let
  val k = airlock_below(i, n)
in
  row_read_at(d, 9 * k)
end
fun row_put_at{c,b:nat | 4*b + 36 <= c}(d: !BufN(c), b: int(b), row: VisualRow): void = let
  val ()=bufn_set32(d,b,row.start) val ()=bufn_set32(d,b+1,row.finish)
  val ()=bufn_set32(d,b+2,row.width) val ()=bufn_set32(d,b+3,row.line)
  val ()=bufn_set32(d,b+4,row.ordinal) val ()=bufn_set32(d,b+5,row.px)
  val ()=bufn_set32(d,b+6,row.height) val ()=bufn_set32(d,b+7,row.ascent)
in bufn_set32(d,b+8,row.top) end
(* Record n is appended after the table is grown to hold it. *)
fun row_put{c:nat}(d: &BufN(c) >> BufN(c2), n: int, row: VisualRow): #[c2:nat] void = let
  val k = airlock_nat(n)
  val () = bufn_reserve(d, 36 * k + 36)
in
  row_put_at(d, 9 * k, row)
end
(* Word w of a table; the pair (line, line + 1) shares one check. *)
fun word_at{c:nat}(b: !BufN(c), w: int): int = bufn_get32(b,airlock_word(w,bufn_capacity(b)))
(* Guards the line-index contract line >= 0: k = w + 1 >= 1 holds for every line of the table
   (airlock_word stops on the rest); only w = -1 would reach the else, which the type of k
   cannot exclude. *)
fun word_pair_gap{c:nat}(b: !BufN(c), w: int): int = let
  val k = airlock_word(iadd(w,1),bufn_capacity(b))
in if k >= 1 then isub(bufn_get32(b,k),bufn_get32(b,k-1)) else anth_die_int() end
(* The pending-line count is the last word of the line index. *)
fun pending_word{c:nat}(lines: !BufN(c)): int = isub(idiv(bufn_len(lines),WORD32_BYTES),1)
fun pending_get{c:nat}(lines: !BufN(c)): int =
  if ile(bufn_len(lines),0) then 0 else word_at(lines,pending_word(lines))
fun pending_put{c:nat}(lines: !BufN(c),count: int): void =
  if ile(bufn_len(lines),0) then ()
  else bufn_set32(lines,airlock_word(pending_word(lines),bufn_capacity(lines)),count)
implement visual_rows_count(rows,line) = let val+ @VisualRows(t,m,l,d,n,k,plans)=rows
  val ()=buf_index_var(l) val v=word_pair_gap(l,line) val ()=buf_unindex_var(l)
  prval ()=fold@(rows)
in v end
implement visual_rows_at(rows,i) = let val+ @VisualRows(t,m,l,d,n,k,plans)=rows
  val count=airlock_nat(n)
  val ()=buf_index_var(d) val ()=bufn_reserve(d,36*count) val row=row_read(d,count,i) val ()=buf_unindex_var(d)
  prval ()=fold@(rows)
in row end
implement visual_rows_first(rows,line) = let val+ @VisualRows(t,m,l,d,n,k,plans)=rows
  val ()=buf_index_var(l) val v=word_at(l,line) val ()=buf_unindex_var(l)
  prval ()=fold@(rows)
in v end
(* The line table is grown to hold word `line` first, so the store is proven. *)
implement visual_rows_close_line(rows,line) = let val+ @VisualRows(t,m,l,d,n,k,plans)=rows
  val at=airlock_nat(line)
  val ()=buf_index_var(l) val ()=bufn_reserve(l,4*at+4) val ()=bufn_set32(l,at,n) val ()=buf_unindex_var(l)
  prval ()=fold@(rows)
in () end
implement visual_rows_offset(rows,source) = let val+ @VisualRows(t,m,l,d,n,k,plans)=rows
  val ()=buf_index_var(m) val v=word_at(m,source) val ()=buf_unindex_var(m)
  prval ()=fold@(rows)
in v end
(* Guards the representability limit: 9 words * 4 bytes * VISUAL_ROW_MAX_COUNT must stay below
   2^31 (int32 byte offsets). Over a hundred million wrapped rows cannot be indexed any more. *)
fun capacity(rows: &VisualRows >> VisualRows): void = anth_die_void()
fun append(rows: &VisualRows >> VisualRows,row: VisualRow): void = let val+ ~VisualRows(t,m,l,old,n,k,plans)=rows var d: Buf=old
  val ()=buf_index_var(d) val ()=row_put(d,n,row) val ()=buf_unindex_var(d)
in rows := VisualRows(t,m,l,d,iadd(n,1),k,plans) end
implement visual_rows_append(rows,row) = let val+ VisualRows(t,m,l,data,n,k,plans)=rows
in if ige(n,VISUAL_ROW_MAX_COUNT) then capacity(rows) else append(rows,row) end
(* left = hi - lo: every step moves lo up past mid or hi down to mid, so the range shrinks by
   at least one; left = 0 means lo >= hi, the same answer as the empty-range test. *)
fun search{n:nat} .<n>. (left: int(n),rows: !VisualRows,x: int,lo: int,hi: int): int =
  if left = 0 then imax(0,isub(lo,1)) else if ige(lo,hi) then imax(0,isub(lo,1)) else let
    val mid=iadd(lo,idiv(isub(hi,lo),2)) val row=visual_rows_at(rows,mid)
  in if ile(row.start,x) then search(left-1,rows,x,iadd(mid,1),hi) else search(left-1,rows,x,lo,mid) end
implement visual_rows_find(rows,offset) = let val+ VisualRows(t,m,l,d,n,k,plans)=rows
in search(airlock_nat(n),rows,offset,0,n) end
fun line_is_pending{cl,cd:nat}(l: !BufN(cl),d: !BufN(cd),n: int,line: int): bool = let
  val first=word_at(l,line)
in if ilt(first,n) then
    (if ilt(first,word_at(l,iadd(line,1))) then ieq(word_at(d,iadd(imul(first,VISUAL_ROW_WORDS),VISUAL_ROW_WIDTH)),VISUAL_ROW_PENDING_WIDTH) else false)
  else false end
implement visual_rows_line_pending(rows,line) = let val+ @VisualRows(t,m,l,d,n,k,plans)=rows
  val ()=buf_index_var(l) val ()=buf_index_var(d)
  val v=line_is_pending(l,d,n,line)
  val ()=buf_unindex_var(d) val ()=buf_unindex_var(l)
  prval ()=fold@(rows)
in v end
implement visual_rows_pending(rows) = let val+ @VisualRows(t,m,l,d,n,k,plans)=rows
  val ()=buf_index_var(l) val v=pending_get(l) val ()=buf_unindex_var(l)
  prval ()=fold@(rows)
in v end
implement visual_rows_set_pending(rows,count) = let val+ @VisualRows(t,m,l,d,n,k,plans)=rows
  val ()=buf_index_var(l) val ()=pending_put(l,count) val ()=buf_unindex_var(l)
  prval ()=fold@(rows)
in () end
