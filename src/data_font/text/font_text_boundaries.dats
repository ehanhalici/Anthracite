#include "data_font/text/font_text_internal.hats"
staload "data_font/native/text/native_text_analysis.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/bidi/bidi_types.sats"
fun break_code(b: LineBreak): int = case+ b of
  | BreakForbidden() => 1 | BreakOptional() => 3 | BreakMandatory() => 5
fun fallback_flags(n: int): Buf = let
  val sn = airlock_nat(imax(0, n))
  val flags = bufn_make(sn + 1)
  val () = bufn_set(flags, sn, 5)
in buf_index_close(flags) end
(* A scalar start comes from the analysis; it is parsed once against the flag table and an
   out-of-range one is reported as false (the caller falls back to the no-break table). *)
fun flag_put{c:nat}(flags: !BufN(c),at: int,code: int): bool = let val s=airlock_int(at)
in if s >= 0 then (if s < bufn_capacity(flags) then let val ()=bufn_set(flags,s,code) in true end else false) else false end
fun fill{n,c:nat} .<n>. (left: int(n),a: !NativeTextAnalysis,flags: !BufN(c),i: int): bool =
  if left = 0 then true else let val+ NativeTextAnalysis(text,bidi,scripts,breaks,graphemes,source_length)=a
    val ok=if native_text_analysis_grapheme(a,i) then
      flag_put(flags,scalar_start(text,i),break_code(native_text_analysis_break(a,i))) else true
  in if ok then fill(left-1,a,flags,iadd(i,1)) else false end
fun analyzed(assets: !NativeTextAssets,b: !Buf,n: int): Buf = case+ native_text_analyze(assets,b,n,AutoLtr()) of
  | ~NativeAnalysisRejected(e) => fallback_flags(n)
  | ~NativeAnalysisAccepted(a) => let val safe_n = airlock_nat(imax(0, n))
    val flags=bufn_make(safe_n+1)
    val filled=fill(airlock_nat(native_text_analysis_count(a)),a,flags,0)
    val ()=bufn_set(flags,safe_n,5) val ()=native_text_analysis_dispose(a)
  in if filled then buf_index_close(flags) else let val ()=bufn_free(flags) in fallback_flags(n) end end
fun active{b:bool}(state: !option_vt(FontTextSession,b),source: !Buf,n: int): Buf = case+ state of
  | None_vt() => fallback_flags(n) | Some_vt(session) => let val+ FontTextSession(assets,cache,p,f,m)=session
  in analyzed(assets,source,n) end
implement font_text_boundaries(f,b,n) = let val state=font_text_take(f)
  val flags=active(state,b,n) val ()=font_text_put(f,state)
in flags end

fun metrics_fallback(length: int): @(Buf, Buf) = let
  val safe_n = imax(0, length)
  val flags = fallback_flags(safe_n)
  val advances = buf_make(imul(iadd(safe_n, 1), WORD32_BYTES))
in @(flags, advances) end
fun cached_metrics{b:bool}(state: !option_vt(FontTextCache,b),length: int): @(Buf,Buf) = case+ state of
  | None_vt() => metrics_fallback(length)
  | Some_vt(cache) => let val+ FontTextCache(key,layout,px,tail)=cache
    in font_span_wrap_metrics(layout,length) end
(* The scan starts at i and stays inside the flag table: the byte at the source length is a mandatory break, so a table
   walk that reaches the end of the table without one is a broken analysis. *)
fun mandatory{m,i,c:nat | i+m <= c} .<m>. (left: int(m),flags: !BufN(c),i: int(i)): [j:nat | i <= j; j <= i+m] int(j) =
  if left = 0 then i else if ieq(bufn_get(flags,i),5) then i else mandatory(left-1,flags,i+1)
(* The segment end: the start is parsed once against the table; None when it lies outside. *)
fun segment_end{c:nat}(flags: !BufN(c),room: int,base: int): Option_vt(int) = let
  val i=airlock_int(iadd(base,1))
in if i >= 0 then (if i <= bufn_capacity(flags) then let val avail=bufn_capacity(flags)-i val r=airlock_nat(room)
    in if r <= avail then Some_vt(mandatory(r,flags,i)) else Some_vt(mandatory(avail,flags,i)) end
    else None_vt()) else None_vt() end
(* Segment words 1..count land at base+1..base+count of the whole tables. *)
fun merge{m,i,b,c,d,e,g:nat | b+i+m <= c; 4*(b+i+m) <= d; i+m <= e; 4*(i+m) <= g} .<m>. (left: int(m),flags: !BufN(c),
  advances: !BufN(d),local_flags: !BufN(e),local_advances: !BufN(g),base: int(b),total: int,i: int(i)): void =
  if left = 0 then () else let
    val ()=bufn_set(flags,base+i,bufn_get(local_flags,i))
    val sum=g0int2int_int_llint(total)+g0int2int_int_llint(bufn_get32(local_advances,i))
    val ()=bufn_set32(advances,base+i,airlock_i32(sum))
  in merge(left-1,flags,advances,local_flags,local_advances,base,total,i+1) end
(* The segment range is parsed once against all four tables; a range that does not fit is a broken segmentation (false). *)
fun merge_segment{c,d,e,g:nat}(flags: !BufN(c),advances: !BufN(d),local_flags: !BufN(e),local_advances: !BufN(g),
  base: int,finish: int): bool = let val b=airlock_int(base) val fin=airlock_int(finish)
in if b >= 0 then (if b <= fin then (if fin < bufn_capacity(flags) then (if 4*fin+4 <= bufn_capacity(advances) then
    (if fin-b+1 <= bufn_capacity(local_flags) then (if 4*(fin-b)+4 <= bufn_capacity(local_advances) then let
      val ()=merge(fin-b,flags,advances,local_flags,local_advances,b,bufn_get32(advances,b),1) in true end
      else false) else false) else false) else false) else false) else false end
fun segment_metrics(f: !Font,assets: !NativeTextAssets,cache: &Option_vt(FontTextCache) >> _,
  source: !Buf,start: int,finish: int,options: FontSpanOptions): @(Buf,Buf) = let
  val seg_len = imax(0, isub(finish, start))
  var segment=buf_make(imax(1, seg_len)) val ()=buf_append_at(segment,source,start,seg_len)
  val error=font_text_cache_prepare(cache,f,assets,segment,seg_len,options)
  val result = (case+ error of
    | ~None_vt() => cached_metrics(cache, seg_len)
    | ~Some_vt(e) => metrics_fallback(seg_len)): @(Buf, Buf)
  val ()=buf_free(segment)
in result end
fun merged_segment{c,d:nat}(flags: !BufN(c),advances: !BufN(d),local_flags: Buf,local_advances: Buf,base: int,finish: int): bool = let
  val lf=buf_index_open(local_flags) val la=buf_index_open(local_advances)
  val merged=merge_segment(flags,advances,lf,la,base,finish)
  val ()=bufn_free(lf) val ()=bufn_free(la)
in merged end
fun segment_step{c,d:nat}(f: !Font,assets: !NativeTextAssets,cache: &Option_vt(FontTextCache) >> _,
  source: !Buf,flags: !BufN(c),advances: !BufN(d),base: int,finish: int,options: FontSpanOptions): bool = let
  val (local_flags,local_advances)=segment_metrics(f,assets,cache,source,base,finish,options)
in merged_segment(flags,advances,local_flags,local_advances,base,finish) end
(* left is the number of source bytes past base; a segment ends at a mandatory
   break, so the cursor advances by a proven positive step. False when a segment does not fit the tables. *)
fun segments{n,c,d:nat} .<n>. (left: int(n),f: !Font,assets: !NativeTextAssets,cache: &Option_vt(FontTextCache) >> _,
  source: !Buf,flags: !BufN(c),advances: !BufN(d),base: int,options: FontSpanOptions): bool =
  if left = 0 then true else
  case+ segment_end(flags,imax(0,isub(buf_len(source),base)),base) of
  | ~None_vt() => false
  | ~Some_vt(finish) => let
    val merged=segment_step(f,assets,cache,source,flags,advances,base,finish,options)
    val next=imax(iadd(base,1),finish) val step=airlock_pos(isub(next,base))
  in if not(merged) then false else if step < left then segments(left-step,f,assets,cache,source,flags,advances,next,options) else true end
fun split_result(ok: bool,flags: Buf,advances: Buf,length: int): @(Buf,Buf) =
  if ok then @(flags,advances) else let val ()=buf_free(flags) val ()=buf_free(advances) in metrics_fallback(length) end
fun split_tables{c,d:nat}(f: !Font,assets: !NativeTextAssets,cache: &Option_vt(FontTextCache) >> _,
  source: !Buf,flags: BufN(c),advances: BufN(d),length: int,options: FontSpanOptions): @(Buf,Buf) = let
  val ok=segments(airlock_nat(imax(0,buf_len(source))),f,assets,cache,source,flags,advances,0,options)
in split_result(ok,buf_index_close(flags),buf_index_close(advances),length) end
fun split_metrics(f: !Font,assets: !NativeTextAssets,cache: &Option_vt(FontTextCache) >> _,
  source: !Buf,length: int,options: FontSpanOptions): @(Buf,Buf) =
  split_tables(f,assets,cache,source,buf_index_open(analyzed(assets,source,length)),
    buf_index_open(buf_make(imul(iadd(imax(0,length),1),WORD32_BYTES))),length,options)
fun metrics_result(error: Option_vt(FontSpanFailure),f: !Font,assets: !NativeTextAssets,
  cache: &Option_vt(FontTextCache) >> _,b: !Buf,length: int,options: FontSpanOptions): @(Buf,Buf) =
  case+ error of | ~Some_vt(e) => (case+ e of
    | SpanParagraph() => split_metrics(f,assets,cache,b,length,options)
    | SpanAnalysis() => metrics_fallback(length)
    | SpanItems() => metrics_fallback(length)
    | SpanContext() => metrics_fallback(length)
    | SpanShaping() => metrics_fallback(length)
    | SpanCapacity() => metrics_fallback(length)
    | SpanOverflow() => metrics_fallback(length)
    | SpanMissing() => metrics_fallback(length)
    | SpanUnsupported() => metrics_fallback(length))
    | ~None_vt() => cached_metrics(cache,length)
fun session_metrics(f: !Font,session: &FontTextSession >> FontTextSession,b: !Buf,length: int): @(Buf,Buf) = let
  val+ ~FontTextSession(assets,old,primary,fallback,m)=session
  var cache: Option_vt(FontTextCache)=old val px=font_get_px(f)
  val options: FontSpanOptions= @{primary=primary,fallback=fallback,scale= @{xPpem=px,yPpem=px}}
  val error=font_text_cache_prepare(cache,f,assets,b,length,options)
  val result=metrics_result(error,f,assets,cache,b,length,options)
  val ()=session := FontTextSession(assets,cache,primary,fallback,m)
in result end
fun active_metrics(f: !Font,state: &Option_vt(FontTextSession) >> _,b: !Buf,length: int): @(Buf,Buf) = case+ state of
  | @None_vt() => let prval ()=fold@(state) in metrics_fallback(length) end
  | @Some_vt(session) => let val result=session_metrics(f,session,b,length) prval ()=fold@(state) in result end
implement font_text_wrap_metrics(f,b,length) = let var state=font_text_take(f)
  val result=active_metrics(f,state,b,length) val ()=font_text_put(f,state)
in result end
