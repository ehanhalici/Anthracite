#include "data_font/text/span/font_span_internal.hats"
macdef WRAP_PREFIX_MAX_SOURCE_BYTES = 536870910
fun break_code(b: LineBreak): int = case+ b of
  | BreakForbidden() => 1 | BreakOptional() => 3 | BreakMandatory() => 5
(* A scalar start or a tab end comes from the analysis; each is parsed once against the
   buffer it indexes, and an out-of-range one is reported as false (the caller falls back). *)
fun flag_put{c:nat}(flags: !BufN(c),at: int,code: int): bool = let val s=airlock_int(at)
in if s >= 0 then (if s < bufn_capacity(flags) then let val ()=bufn_set(flags,s,code) in true end else false) else false end
fun advance_put{d:nat}(advances: !BufN(d),at: int,value: int): bool = let val s=airlock_int(at)
in if s >= 0 then (if 4*s+4 <= bufn_capacity(advances) then let val ()=bufn_set32(advances,s,value) in true end else false) else false end
fun flags_fill{n,c:nat} .<n>. (left: int(n),a: !NativeTextAnalysis,flags: !BufN(c),i: int): bool =
  if left = 0 then true else let val+ NativeTextAnalysis(text,bidi,scripts,breaks,graphemes,source_length)=a
    val ok=if native_text_analysis_grapheme(a,i) then
      flag_put(flags,scalar_start(text,i),break_code(native_text_analysis_break(a,i))) else true
  in if ok then flags_fill(left-1,a,flags,iadd(i,1)) else false end
fun parts_fill{m,n,i,c,d,L:nat | i+m <= n; L+1 <= c; 4*L+4 <= d} .<m>. (left: int(m),layout: !FontSpanLayoutOf(n),flags: !BufN(c),advances: !BufN(d),
  i: int(i),length: int(L)): bool =
  if left = 0 then true else let
    val part=font_span_part_at(layout,i)
    val+ FontSpanLayout(a,items,runs,parts,order,count,width,direction)=layout
    val ok=case+ part.kind of
      | SpanTextPart() => let val ()=font_span_runs_advances(runs,i,flags,advances,length) in true end
      | SpanTabPart() => advance_put(advances,part.sourceEnd,part.width)
      | SpanLineEndPart() => true | SpanSkipPart() => true
  in if ok then parts_fill(left-1,layout,flags,advances,i+1,length) else false end
fun prefix_fill{n,i,d,L:nat | 4*L+4 <= d; i+n <= L+1} .<n>. (left: int(n),advances: !BufN(d),i: int(i),length: int(L),total: llint): void =
  if left = 0 then () else let
    val next=total+g0int2int_int_llint(bufn_get32(advances,i))
    val ()=bufn_set32(advances,i,airlock_i32(next))
  in prefix_fill(left-1,advances,i+1,length,next) end
(* Invariant: callers pass the source byte length of an analysed document, 0..WRAP_PREFIX_MAX_SOURCE_BYTES. *)
fun capacity_abort(): void = anth_die_void()
fun capacity_failed(): @(Buf,Buf) = let val ()=capacity_abort() in @(buf_make(0),buf_make(0)) end
(* An analysis whose indices do not fit the tables is a broken layout: no break opportunities and zero advances. *)
fun unbroken{L:nat}(flags: BufN(L+1),advances: BufN(4*L+4),length: int(L)): @(Buf,Buf) = let
  val ()=bufn_free(flags) val ()=bufn_free(advances)
  val plain=bufn_make(length+1) val zero=bufn_make(4*length+4)
  val ()=bufn_set(plain,length,5)
in @(buf_index_close(plain),buf_index_close(zero)) end
fun finished{L:nat}(flags: BufN(L+1),advances: BufN(4*L+4),length: int(L),ok: bool): @(Buf,Buf) =
  if ok then let val ()=prefix_fill(length,advances,1,length,0LL) in @(buf_index_close(flags),buf_index_close(advances)) end
  else unbroken(flags,advances,length)
fun filled{n,L:nat}(layout: !FontSpanLayoutOf(n),length: int(L)): @(Buf,Buf) = let
  val flags=bufn_make(length+1) val advances=bufn_make(4*length+4)
  val+ FontSpanLayout(a,items,runs,parts,order,count,width,direction)=layout
  val scanned=flags_fill(airlock_nat(native_text_analysis_count(a)),a,flags,0)
  val ended=if scanned then flag_put(flags,length,5) else false
  val ok=if ended then parts_fill(count,layout,flags,advances,0,length) else false
in finished(flags,advances,length,ok) end
implement font_span_wrap_metrics(layout,length) =
  if ilt(length,0) orelse igt(length,WRAP_PREFIX_MAX_SOURCE_BYTES) then capacity_failed()
  else filled(layout,airlock_nat(length))
