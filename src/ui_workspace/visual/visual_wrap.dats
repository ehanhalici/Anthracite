#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Initial allocation policy; capacities are measured in bytes. *)
macdef VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES = 256
macdef SHAPE_UNITS_PER_PIXEL = 64

staload "airlock.sats"
staload "os/fs.sats"
staload "mem.sats"
staload "core_runtime/performance.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/private/font_storage.sats"
staload "core_render/render.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/span/font_span.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/native/text/native_text_analysis.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "ui_workspace/visual/visual_layout.sats"
datavtype ExactRow = ExactRow of (int, int, Option_vt(FontSpanLayout))

fun units_to_pixels(units: int): int =
  if ile(units, 0) then 0
  else iadd(idiv(units, SHAPE_UNITS_PER_PIXEL), if ieq(imod(units, SHAPE_UNITS_PER_PIXEL), 0) then 0 else 1)

fun span_pixels(layout: !FontSpanLayout): int =
  units_to_pixels(font_span_width(layout))

fun span_extent_pixels(advances: !Buf, base: int, a: int, b: int): int = let
  val ia = imax(0, isub(a, base))
  val ib = imax(ia, isub(b, base))
in units_to_pixels(isub(buf_get32(advances, ib), buf_get32(advances, ia))) end

(* left = positions still to test (endpos - i). *)
fun boundary_run{n:nat} .<n>. (left: int(n),flags: !Buf,i: int): int =
  if left = 0 then i else if ine(buf_get(flags,i),0) then i
  else boundary_run(left-1,flags,iadd(i,1))
fun boundary(flags: !Buf,i: int,endpos: int): int =
  boundary_run(airlock_nat(imax(0,isub(endpos,i))),flags,i)
fun span_left(stop: int,p: int): [k:nat] int(k) = airlock_nat(imax(0,isub(stop,p)))
(* Prefix advances select a candidate without reshaping overlapping prefixes.
   Logical source positions, not visual bidi caret coordinates, are monotonic. *)
(* left = source positions still to visit (stop - p); each step moves p forward and is taken
   only while the remaining span shrinks. *)
fun fit{n:nat} .<n>. (left: int(n),flags: !Buf,advances: !Buf,base: int,start: int,
  stop: int,p: int,last: int,allowed: int,width: int): int = let
    val extent=isub(buf_get32(advances,isub(p,base)),buf_get32(advances,isub(start,base)))
    val pixels=units_to_pixels(extent)
  in if igt(pixels,width) then if igt(allowed,start) then allowed else if igt(last,start) then last else p
    else if ige(p,stop) orelse ieq(buf_get(flags,isub(p,base)),5) then p else let
      val best=if ieq(buf_get(flags,isub(p,base)),3) then p else allowed
      val next=iadd(base,boundary(flags,iadd(isub(p,base),1),isub(stop,base)))
      val next_left=span_left(stop,next)
    in if next_left < left then fit(next_left,flags,advances,base,start,stop,next,p,best,width) else p end end
(* left = positions still to test (p - lower). *)
fun previous_run{n:nat} .<n>. (left: int(n),flags: !Buf,p: int,lower: int,best: int): int =
  if left = 0 then best
  else if ige(buf_get(flags,p),3) then p
  else previous_run(left-1,flags,isub(p,1),lower,if ieq(best,lower) andalso igt(buf_get(flags,p),0) then p else best)
fun previous(flags: !Buf,p: int,lower: int,best: int): int =
  previous_run(airlock_nat(imax(0,isub(p,lower))),flags,p,lower,best)
(* Joining/kerning can change at a row edge: shape the actual row and shrink
   if needed. A single oversized cluster is allowed, ensuring forward progress. *)
fun exact_row_fallback(advances: !Buf, base: int, a: int, b: int): ExactRow =
  ExactRow(b, span_extent_pixels(advances, base, a, b), None_vt())

(* left = source positions between a and b: every retry shrinks the row, so the span shrinks. *)
fun exact_row{n:nat} .<n>. (
  left: int(n), f: !Font, analysis: !NativeTextAnalysis, flags: !Buf, advances: !Buf,
  base: int, a: int, b: int, target: int
): ExactRow =
  if left = 0 then exact_row_fallback(advances, base, a, b)
  else case+ font_text_line_plan(f, analysis, isub(a, base), isub(b, base)) of
    | ~FontSpanRejected(error) => exact_row_fallback(advances, base, a, b)
    | ~FontSpanAccepted(layout) => let
        val width = span_pixels(layout)
      in
        if ile(width, target) then ExactRow(b, width, Some_vt(layout))
        else let
          val prev = iadd(base, previous(flags, isub(isub(b, base), 1), isub(a, base), isub(a, base)))
          val next_left = span_left(prev, a)
        in
          if ile(prev, a) then ExactRow(b, width, Some_vt(layout))
          else if next_left < left then let val () = font_span_dispose(layout) in
            exact_row(next_left, f, analysis, flags, advances, base, a, prev, target)
          end
          else ExactRow(b, width, Some_vt(layout))
        end
      end
fun is_specialized_block(k: NodeKind): bool =
  is_kind(k, KQuote) orelse is_kind(k, KCallout) orelse is_kind(k, KCode)
  orelse is_kind(k, KTable) orelse is_kind(k, KTableRow) orelse is_kind(k, KTableCell)

fun advance_wrap_cursor{n:nat} .<n>. (fuel: int(n), d: !Doc, cur: int, nn: int, pos: int): int =
  if fuel = 0 then cur
  else if cur >= nn then nn
  else if doc_node_end(d, cur) <= pos orelse not(is_specialized_block(doc_node_kind(d, cur))) then
    advance_wrap_cursor(fuel - 1, d, iadd(cur, 1), nn, pos)
  else cur

fun block_kind_at{n:nat} .<n>. (fuel: int(n), d: !Doc, pos: int, i: int, nn: int, best_k: NodeKind): NodeKind =
  if fuel = 0 then best_k
  else if i >= nn then best_k
  else let
    val st = doc_node_start(d, i)
  in
    if st > pos then best_k
    else let
      val en = doc_node_end(d, i)
      val covers = ilt(pos, en)
      val k = doc_node_kind(d, i)
      val new_k = if covers andalso is_specialized_block(k) then k else best_k
    in
      block_kind_at(fuel - 1, d, pos, iadd(i, 1), nn, new_k)
    end
  end

fun line_target_width_kind(k: NodeKind, default_w: int): int =
  if is_kind(k, KQuote) orelse is_kind(k, KCallout) then imax(32, isub(default_w, 24))
  else if is_kind(k, KCode) then imax(32, isub(default_w, 16))
  else default_w

typedef RowStyle = VisualRowStyle

fun append_known(rows: &VisualRows >> VisualRows,a: int,b: int,line: int,ordinal: int,width: int,rs: RowStyle): void =
  visual_rows_append(rows,@{start=a,finish=b,width=width,line=line,ordinal=ordinal,
    px=rs.px,height=rs.height,ascent=rs.ascent,top=rs.top})

fun put_opt_layout(plans: !VisualPlans, count: int, opt: Option_vt(FontSpanLayout)): void =
  case+ opt of
  | ~None_vt() => ()
  | ~Some_vt(layout) =>
      if ilt(count, VISUAL_ROW_PLAN_CACHE_ENTRIES) then visual_plans_put(plans, count, layout)
      else font_span_dispose(layout)

fun row_fit_measure(
  f: !Font, analysis: !NativeTextAnalysis, flags: !Buf, advances: !Buf,
  base: int, a: int, candidate: int, b: int, target_w: int
): ExactRow = let
  val approx_w = span_extent_pixels(advances, base, a, candidate)
  val on_break = ige(candidate, b) orelse ige(buf_get(flags, isub(candidate, base)), 3)
in
  if on_break andalso ile(approx_w, target_w) then ExactRow(candidate, approx_w, None_vt())
  else exact_row(span_left(candidate, a), f, analysis, flags, advances, base, a, candidate, target_w)
end

(* left = source positions still to lay out (b - a); a row always ends past a, so the span shrinks. *)
fun line_rows{n:nat} .<n>. (left: int(n),f: !Font,rows: &VisualRows >> VisualRows,analysis: !NativeTextAnalysis,flags: !Buf,advances: !Buf,
  base: int,a: int,b: int,line: int,ordinal: int,target_w: int,rs: RowStyle): void =
  if left = 0 then () else if ige(a,b) then () else let
    val+ VisualRows(text,map,lines,data,count,key,plans)=rows
    val next=iadd(base,boundary(flags,iadd(isub(a,base),1),isub(b,base)))
    val candidate=fit(span_left(b,next),flags,advances,base,a,b,next,a,a,target_w)
    val+ ~ExactRow(endpos,width,opt_layout)=row_fit_measure(f,analysis,flags,advances,base,a,candidate,b,target_w)
    val ()=put_opt_layout(plans,count,opt_layout)
    val next_a=imax(iadd(a,1),endpos)
    val ()=append_known(rows,a,next_a,line,ordinal,width,rs)
    val next_left=span_left(b,next_a)
  in if next_left < left then line_rows(next_left,f,rows,analysis,flags,advances,base,next_a,b,line,iadd(ordinal,1),target_w,rs) else () end

fun mandatory_inside{n:nat} .<n>. (left: int(n),flags: !Buf,index: int): bool =
  if left = 0 then false else ieq(buf_get(flags,index),5) orelse mandatory_inside(left-1,flags,iadd(index,1))
fun wrap_single(f: !Font,rows: &VisualRows >> _,analysis: !NativeTextAnalysis,layout: FontSpanLayout,
  line: int,a: int,b: int,target: int,rs: RowStyle): void = let
  val (flags,advances)=font_span_wrap_metrics(layout,isub(b,a)) val width=span_pixels(layout)
  val simple=ile(width,target) andalso not(mandatory_inside(airlock_nat(imax(0,isub(isub(b,a),1))),flags,1))
  val ()=if simple then let val+ VisualRows(t,m,l,data,count,key,plans)=rows
      val ()=put_opt_layout(plans,count,Some_vt(layout))
    in append_known(rows,a,b,line,0,width,rs) end
    else let val ()=font_span_dispose(layout)
    in line_rows(span_left(b,a),f,rows,analysis,flags,advances,a,a,b,line,0,target,rs) end
  val ()=buf_free(flags)
in buf_free(advances) end
fun wrap_analyzed(f: !Font,rows: &VisualRows >> _,analysis: NativeTextAnalysis,source: !Buf,line: int,a: int,b: int,target: int,rs: RowStyle): void = let
  val ()=case+ font_text_line_plan(f,analysis,0,isub(b,a)) of
    | ~FontSpanAccepted(layout) => wrap_single(f,rows,analysis,layout,line,a,b,target,rs)
    | ~FontSpanRejected(error) => let val (flags,advances)=font_text_wrap_metrics(f,source,isub(b,a))
        val ()=line_rows(span_left(b,a),f,rows,analysis,flags,advances,a,a,b,line,0,target,rs)
        val ()=buf_free(flags)
      in buf_free(advances) end
  val+ VisualRows(t,m,l,data,count,key,plans)=rows
  val bytes=native_text_analysis_memory_bytes(analysis)
in visual_paragraph_put(plans,line,VisualParagraph(analysis,a,isub(b,a),bytes)) end
fun line_row_style(d: !Doc,key: VisualKey,line: int): RowStyle = let
  val prev=ilt(line,key.rawStart) orelse igt(line,key.rawFinish)
  val hk=if prev then doc_line_heading_kind(d,line) else KNone
  val @(snum,sden)=doc_heading_scale_of(hk)
in
  if prev andalso igt(snum,sden) then let
    val rpx=imax(1,imin(96,idiv(imul(key.px,snum),sden)))
    val rh=imax(1,idiv(imul(key.height,rpx),imax(1,key.px)))
    val rasc=imax(1,idiv(imul(key.ascent,rpx),imax(1,key.px)))
  in @{px=rpx,height=rh,ascent=rasc,top=doc_heading_top_pad_of(hk)} end
  else @{px=key.px,height=key.height,ascent=key.ascent,top=0}
end
fun wrap_projected_line(f: !Font,rows: &VisualRows >> _,line: int,a: int,b: int,target_w: int,rs: RowStyle,scratch: &Buf >> _): void = let
  val+ VisualRows(text,map,lines,data,count,key,plans)=rows
  val ()=buf_set_len(scratch,0) val ()=buf_append_at(scratch,text,a,isub(b,a))
  val old_px=font_get_px(f)
  val ()=font_set_px_val(f,rs.px)
  val ()=case+ font_text_paragraph_analysis(f,scratch,isub(b,a)) of
    | ~NativeAnalysisRejected(error) => append_known(rows,a,b,line,0,0,rs)
    | ~NativeAnalysisAccepted(analysis) => wrap_analyzed(f,rows,analysis,scratch,line,a,b,target_w,rs)
in
  font_set_px_val(f,old_px)
end
implement visual_wrap_line_input(d,rows,line,cur) = let
  val st=doc_line_start(d,line)
  val raw=if ilt(iadd(line,1),doc_nlines(d)) then doc_line_start(d,iadd(line,1)) else doc_len(d)
  val en0=if igt(raw,st) andalso ieq(doc_byte(d,isub(raw,1)),CHAR_LF) then isub(raw,1) else raw
  val en=if igt(en0,st) andalso ieq(doc_byte(d,isub(en0,1)),CHAR_CR) then isub(en0,1) else en0
  val a=visual_rows_offset(rows,st) val b=visual_rows_offset(rows,en)
  val+ VisualRows(text,map,lines,data,count,key,plans)=rows
  val nn = doc_nnodes(d)
  val () = cur := advance_wrap_cursor(span_left(nn, cur), d, cur, nn, st)
  val k = block_kind_at(span_left(nn, cur), d, st, cur, nn, KNone)
  val in_scope=ilt(st,key.sourceFinish) andalso igt(raw,key.sourceStart)
in @{line=line,a=a,b=imax(a,b),target=line_target_width_kind(k,key.width),style=line_row_style(d,key,line),
    shaped=igt(b,a) andalso in_scope} end

(* Appends the rows of one source line. exact=false records a placeholder row
   instead of shaping (VISUAL_ROW_PENDING_WIDTH) and returns 1 for it. *)
fun one(f: !Font,r: !Rend,d: !Doc,rows: &VisualRows >> VisualRows,line: int,cur: &int >> _,scratch: &Buf >> _,exact: bool): int = let
  val input=visual_wrap_line_input(d,rows,line,cur)
  val+ VisualRows(text,map,lines,data,count,key,plans)=rows val ()=buf_set32(lines,line,count)
in if not(input.shaped) then let val ()=append_known(rows,input.a,input.b,line,0,0,input.style) in 0 end
  else if not(exact) then let val ()=append_known(rows,input.a,input.b,line,0,VISUAL_ROW_PENDING_WIDTH,input.style) in 1 end
  else let val ()=performance_note(PERF_WRAP_LINES,1)
    val ()=wrap_projected_line(f,rows,line,input.a,input.b,input.target,input.style,scratch) in 0 end end

fun close_lines(rows: !VisualRows,line: int): void = let
  val+ VisualRows(t,m,l,data,count,key,plans)=rows in buf_set32(l,line,count) end

fun lines{n:nat} .<n>. (left: int(n),f: !Font,r: !Rend,d: !Doc,rows: &VisualRows >> VisualRows,i: int,
  cur: &int >> _,scratch: &Buf >> _,exact: bool,pending: int): int =
  if left = 0 then let val ()=close_lines(rows,i) in pending end
  else let val p=one(f,r,d,rows,i,cur,scratch,exact)
  in lines(left-1,f,r,d,rows,iadd(i,1),cur,scratch,exact,iadd(pending,p)) end

fun fill(f: !Font,r: !Rend,d: !Doc,rows: &VisualRows >> VisualRows,exact: bool): void = let
  val () = performance_note(PERF_WRAP_BUILDS, 1)
  var scratch = buf_make(VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES)
  var cur: int = 0
  val pending = lines(airlock_nat(doc_nlines(d)), f, r, d, rows, 0, cur, scratch, exact, 0)
  val () = visual_rows_set_pending(rows, pending)
in
  buf_free(scratch)
end
implement visual_wrap_fill(f,r,d,rows) = fill(f,r,d,rows,true)
implement visual_wrap_build(f,r,d,rows,exact) = fill(f,r,d,rows,exact)

(* Splicing: rows of lines that stay as they are are block-copied from the old
   storage, chosen pending lines are shaped in place. Row indices after the
   first shaped line shift, so cached plans from there on are dropped first. *)
(* Line `line` spans rows [first, next): the two words are one checked record. *)
fun line_pair_in{c:nat}(lines: !BufN(c),line: int): @(int,int) = let
  val k=airlock_nat(line)
in if bufn_capacity(lines) >= 4*k+8 then @(bufn_get32(lines,k),bufn_get32(lines,k+1)) else @(0,0) end
fun line_pair(lines: &Buf >> _,line: int): @(int,int) = let
  val ()=buf_index_var(lines)
  val r=line_pair_in(lines,line)
  val ()=buf_unindex_var(lines)
in r end
fun copy_line(rows: &VisualRows >> VisualRows,old_lines: &Buf >> _,old_data: !Buf,line: int): void = let
  val pair=line_pair(old_lines,line) val first=pair.0 val count=isub(pair.1,first)
  val+ ~VisualRows(t,m,l,data0,n,k,plans)=rows var data: Buf=data0
  val ()=buf_set32(l,line,n)
  val row_bytes=imul(VISUAL_ROW_WORDS,WORD32_BYTES)
  val ()=buf_ensure(data,imul(iadd(n,count),row_bytes))
  val ()=buf_copy_range(data,imul(n,row_bytes),old_data,imul(first,row_bytes),imul(count,row_bytes))
in rows := VisualRows(t,m,l,data,iadd(n,count),k,plans) end

fun old_pending(old_lines: &Buf >> _,old_data: !Buf,line: int): bool = let
  val pair=line_pair(old_lines,line) val first=pair.0
in ilt(first,pair.1)
  andalso ieq(buf_get32(old_data,iadd(imul(first,VISUAL_ROW_WORDS),VISUAL_ROW_WIDTH)),VISUAL_ROW_PENDING_WIDTH) end

fun within_budget(deadline: lint,wrapped: int): bool =
  ieq(wrapped,0) orelse deadline = 0L orelse mono_ns() < deadline

fun forget_plans_once(rows: !VisualRows,wrapped: int): void =
  if igt(wrapped,0) then () else let val+ VisualRows(t,m,l,data,count,key,plans)=rows
  in visual_plans_forget_from(plans,count) end

fun splice{n:nat} .<n>. (left: int(n),f: !Font,r: !Rend,d: !Doc,rows: &VisualRows >> VisualRows,
  old_lines: &Buf >> _,old_data: !Buf,line: int,range: VisualLineRange,deadline: lint,
  cur: &int >> _,scratch: &Buf >> _,wrapped: VisualWrapped): VisualWrapped =
  if left = 0 then let val ()=close_lines(rows,line) in wrapped end else let
    val chosen=ige(line,range.first) andalso ile(line,range.last) andalso old_pending(old_lines,old_data,line)
      andalso within_budget(deadline,wrapped.count)
    val ()=if chosen then let val ()=forget_plans_once(rows,wrapped.count)
        in seen_int(one(f,r,d,rows,line,cur,scratch,true)) end
      else copy_line(rows,old_lines,old_data,line)
    val next: VisualWrapped=if chosen then
        @{count=iadd(wrapped.count,1),first=if ieq(wrapped.count,0) then line else wrapped.first,last=line}
      else wrapped
  in splice(left-1,f,r,d,rows,old_lines,old_data,iadd(line,1),range,deadline,cur,scratch,next) end

fun has_pending_in{n:nat} .<n>. (left: int(n),rows: !VisualRows,line: int): bool =
  if left = 0 then false else visual_rows_line_pending(rows,line) orelse has_pending_in(left-1,rows,iadd(line,1))

implement visual_wrap_lines(f,r,d,rows,range,deadline) = let
  val nlines=doc_nlines(d)
  val first=imax(0,range.first) val last=imin(isub(nlines,1),range.last)
  val nothing: VisualWrapped= @{count=0,first=0,last= ~1}
in if ile(visual_rows_pending(rows),0) orelse igt(first,last)
    orelse not(has_pending_in(airlock_nat(iadd(isub(last,first),1)),rows,first)) then nothing else let
  val before=visual_rows_pending(rows)
  val+ ~VisualRows(t,m,old_lines0,old_data,n,k,plans)=rows
  var old_lines: Buf=old_lines0
  val fresh_lines=buf_make(buf_len(old_lines)) val ()=buf_zero(fresh_lines) val ()=buf_set_len(fresh_lines,buf_len(old_lines))
  var target=VisualRows(t,m,fresh_lines,buf_make(imax(VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES,buf_cap(old_data))),0,k,plans)
  var scratch = buf_make(VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES)
  var cur: int = 0
  val bounded: VisualLineRange= @{first=first,last=last}
  val wrapped=splice(airlock_nat(nlines),f,r,d,target,old_lines,old_data,0,bounded,deadline,cur,scratch,nothing)
  val ()=visual_rows_set_pending(target,isub(before,wrapped.count))
  val ()=buf_free(scratch) val ()=buf_free(old_lines) val ()=buf_free(old_data)
  val ()=rows := target
in wrapped end end

(* ---- shaping away from the document (workers) ---- *)
fun segment_key(): VisualKey = @{version=0,width=0,px=0,height=0,ascent=0,primary= ~1,fallback= ~1,
  primaryGeneration=0,fallbackGeneration=0,projection=VisualSource(),sourceStart=0,sourceFinish=0,rawStart= ~1,rawFinish= ~2,build=0}
fun append_words(out: &Buf >> _,data: !Buf,words: int): void = let
  val at=buf_len(out) val bytes=imul(words,WORD32_BYTES)
  val ()=buf_ensure(out,iadd(at,bytes))
  val ()=buf_copy_range(out,at,data,0,bytes)
in buf_set_len(out,iadd(at,bytes)) end
implement visual_wrap_segment(f,text,length,target,style,out) = let
  val n=imax(0,length)
  var copy=buf_make(imax(1,n)) val ()=buf_append_at(copy,text,0,n)
  val lines=buf_make(imul(3,WORD32_BYTES)) val ()=buf_zero(lines) val ()=buf_set_len(lines,imul(3,WORD32_BYTES))
  var rows=VisualRows(copy,buf_make(WORD32_BYTES),lines,buf_make(VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES),0,segment_key(),visual_plans_make(0,1))
  var scratch=buf_make(VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES)
  val ()=performance_note(PERF_WRAP_LINES,1)
  val ()=wrap_projected_line(f,rows,0,0,n,target,style,scratch)
  val ()=buf_free(scratch)
  val+ VisualRows(t,m,l,data,count,key,plans)=rows
  val ()=append_words(out,data,imul(count,VISUAL_ROW_WORDS))
  val paragraph=visual_paragraph_take(plans,0)
  val ()=visual_rows_dispose(rows)
in paragraph end

macdef SHAPED_LINE_WORDS = 2
macdef SHAPED_LINE_FIRST = 0
macdef SHAPED_LINE_COUNT = 1
(* Line l owns words 2l and 2l + 1; the capacity test proves the write. *)
fun shaped_clear{c,n,l:nat} .<n>. (left: int(n),index: !BufN(c),line: int(l)): void =
  if left = 0 then ()
  else if bufn_capacity(index) >= SHAPED_LINE_WORDS*4*line + SHAPED_LINE_WORDS*4 then let
    val ()=bufn_set32(index,SHAPED_LINE_WORDS*line+SHAPED_LINE_COUNT,~1)
  in shaped_clear(left-1,index,line+1) end
  else ()  (* invariant: the index holds two words per line *)
implement visual_shaped_make(lines) = let
  val n=imax(0,lines) val bytes=imul(imax(1,imul(n,SHAPED_LINE_WORDS)),WORD32_BYTES)
  val index0=buf_make(bytes) val ()=buf_set_len(index0,bytes)
  val [c:int] opened=buf_index_open(index0)
  val ()=shaped_clear(airlock_nat(n),opened,0)
  val index=buf_index_close(opened)
in VisualShaped(buf_make(VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES),index,visual_paragraphs_make(n),0) end
implement visual_shaped_dispose(shaped) = let val+ ~VisualShaped(rows,index,paragraphs,count)=shaped
  val ()=buf_free(rows) val ()=buf_free(index)
in visual_paragraphs_dispose(paragraphs) end
implement visual_shaped_count(shaped) = let val+ VisualShaped(rows,index,paragraphs,count)=shaped in count end
(* Row r owns words 9r .. 9r + 8 (VISUAL_ROW_WORDS = 9, 36 bytes); the caller proved 36 * (r + left) <= c once for the span. *)
fun shift_rows{c,n,r:nat | 36*(r+n) <= c} .<n>. (left: int(n),out: !BufN(c),row: int(r),a: int,line: int): void =
  if left = 0 then () else let
    val ()=bufn_set32(out,9*row+VISUAL_ROW_START,iadd(a,bufn_get32(out,9*row+VISUAL_ROW_START)))
    val ()=bufn_set32(out,9*row+VISUAL_ROW_FINISH,iadd(a,bufn_get32(out,9*row+VISUAL_ROW_FINISH)))
    val ()=bufn_set32(out,9*row+VISUAL_ROW_LINE,line)
  in shift_rows(left-1,out,row+1,a,line) end
fun shift_span{c:nat}(out: !BufN(c),first: int,count: int,a: int,line: int): void = let
  val r=airlock_nat(first) val n=airlock_nat(count)
in if not(ieq(VISUAL_ROW_WORDS,9)) then ()
  else if bufn_capacity(out) >= 36*(r+n) then shift_rows(n,out,r,a,line) else () end
fun shift_rows_of(out: &Buf >> _,first: int,count: int,a: int,line: int): void = let
  val ()=buf_index_var(out)
  val ()=shift_span(out,first,count,a,line)
in buf_unindex_var(out) end
(* Line record (first, count): one checked record, two proven writes. *)
fun shaped_note_in{c:nat}(index: !BufN(c),line: int,first: int,count: int): void = let
  val k=airlock_nat(imul(line,SHAPED_LINE_WORDS))
in if bufn_capacity(index) >= 4*k+4*SHAPED_LINE_WORDS then let
    val ()=bufn_set32(index,k+SHAPED_LINE_FIRST,first)
  in bufn_set32(index,k+SHAPED_LINE_COUNT,count) end
  else () end
fun shaped_note(index: &Buf >> _,line: int,first: int,count: int): void = let
  val ()=buf_index_var(index)
  val ()=shaped_note_in(index,line,first,count)
in buf_unindex_var(index) end
fun shaped_line_in{c:nat}(index: !BufN(c),line: int): @(int,int) = let
  val k=airlock_nat(imul(line,SHAPED_LINE_WORDS))
in if bufn_capacity(index) >= 4*k+4*SHAPED_LINE_WORDS then @(bufn_get32(index,k+SHAPED_LINE_FIRST),bufn_get32(index,k+SHAPED_LINE_COUNT))
  else @(0,~1) end
fun shaped_line(shaped: !VisualShaped,line: int): @(int,int) = let
  val+ @VisualShaped(rows,index,paragraphs,count)=shaped
  val ()=buf_index_var(index)
  val r=shaped_line_in(index,line)
  val ()=buf_unindex_var(index)
  prval ()=fold@(shaped)
in r end
fun shaped_paragraph(paragraphs: !VisualParagraphs,line: int,a: int,paragraph: Option_vt(VisualParagraph)): void =
  case+ paragraph of
  | ~None_vt() => ()
  | ~Some_vt(p) => let val+ ~VisualParagraph(analysis,base,length,bytes)=p
    in visual_paragraphs_put(paragraphs,line,VisualParagraph(analysis,iadd(base,a),length,bytes)) end
implement visual_shaped_add(shaped,line,a,source,first,count,paragraph) = let
  val+ @VisualShaped(rows,index,paragraphs,lines)=shaped
  val start=idiv(buf_len(rows),imul(VISUAL_ROW_WORDS,WORD32_BYTES))
  val at=buf_len(rows) val bytes=imul(imul(count,VISUAL_ROW_WORDS),WORD32_BYTES)
  val ()=buf_ensure(rows,iadd(at,bytes))
  val ()=buf_copy_range(rows,at,source,imul(imul(first,VISUAL_ROW_WORDS),WORD32_BYTES),bytes)
  val ()=buf_set_len(rows,iadd(at,bytes))
  val ()=shift_rows_of(rows,start,imax(0,count),a,line)
  val ()=shaped_note(index,line,start,count)
  val ()=shaped_paragraph(paragraphs,line,a,paragraph)
  val ()=lines := iadd(lines,1)
in fold@(shaped) end

fun shaped_in_range(shaped: !VisualShaped,line: int): bool = let val+ VisualShaped(rows,index,paragraphs,count)=shaped
in ige(line,0) andalso ilt(imul(line,SHAPED_LINE_WORDS),idiv(buf_len(index),WORD32_BYTES)) end
fun shaped_has(shaped: !VisualShaped,line: int): bool =
  if shaped_in_range(shaped,line) then let val pair=shaped_line(shaped,line) in ige(pair.1,0) end else false
fun take_shaped(rows: &VisualRows >> VisualRows,shaped: !VisualShaped,line: int): void = let
  val line_rec=shaped_line(shaped,line)
  val first=line_rec.0
  val rowcount=line_rec.1
  val+ VisualShaped(source,index,paragraphs,count)=shaped
  val+ ~VisualRows(t,m,l,data0,n,k,plans)=rows var data: Buf=data0
  val ()=buf_set32(l,line,n)
  val row_bytes=imul(VISUAL_ROW_WORDS,WORD32_BYTES)
  val ()=buf_ensure(data,imul(iadd(n,rowcount),row_bytes))
  val ()=buf_copy_range(data,imul(n,row_bytes),source,imul(first,row_bytes),imul(rowcount,row_bytes))
  val paragraph=visual_paragraphs_take(paragraphs,line)
  val ()=case+ paragraph of | ~None_vt() => () | ~Some_vt(p) => visual_paragraph_put(plans,line,p)
in rows := VisualRows(t,m,l,data,iadd(n,rowcount),k,plans) end
fun apply_lines{n:nat} .<n>. (left: int(n),rows: &VisualRows >> VisualRows,old_lines: &Buf >> _,old_data: !Buf,
  shaped: !VisualShaped,line: int,wrapped: VisualWrapped): VisualWrapped =
  if left = 0 then let val ()=close_lines(rows,line) in wrapped end else let
    val chosen=old_pending(old_lines,old_data,line) andalso shaped_has(shaped,line)
    val ()=if chosen then let val ()=forget_plans_once(rows,wrapped.count) in take_shaped(rows,shaped,line) end
      else copy_line(rows,old_lines,old_data,line)
    val next: VisualWrapped=if chosen then
        @{count=iadd(wrapped.count,1),first=if ieq(wrapped.count,0) then line else wrapped.first,last=line}
      else wrapped
  in apply_lines(left-1,rows,old_lines,old_data,shaped,iadd(line,1),next) end
implement visual_wrap_apply(d,rows,shaped) = let
  val nothing: VisualWrapped= @{count=0,first=0,last= ~1}
in if ile(visual_rows_pending(rows),0) orelse ile(visual_shaped_count(shaped),0) then nothing else let
  val before=visual_rows_pending(rows)
  val+ ~VisualRows(t,m,old_lines0,old_data,n,k,plans)=rows
  var old_lines: Buf=old_lines0
  val fresh_lines=buf_make(buf_len(old_lines)) val ()=buf_zero(fresh_lines) val ()=buf_set_len(fresh_lines,buf_len(old_lines))
  var target=VisualRows(t,m,fresh_lines,buf_make(imax(VISUAL_WRAP_FILL_SCRATCH_INITIAL_BYTES,buf_cap(old_data))),0,k,plans)
  val wrapped=apply_lines(airlock_nat(doc_nlines(d)),target,old_lines,old_data,shaped,0,nothing)
  val ()=visual_rows_set_pending(target,isub(before,wrapped.count))
  val ()=buf_free(old_lines) val ()=buf_free(old_data)
  val ()=rows := target
in wrapped end end
