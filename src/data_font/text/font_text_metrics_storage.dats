#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/text/font_text_metrics.sats"
staload "data_font/resources/font.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
fun trace(k: FontTextMetricKey): void =
  if c_strcmp(c_getenv("ANTHRACITE_TRACE_METRIC_MISSES"),"1") = 0 then
    println!("event=metric_miss length=",k.length," bucket=",k.bucket) else ()
implement font_text_metrics_make() = FontTextMetrics(bufn_make(1703936),bufn_make(2097152),0)
implement font_text_metrics_dispose(m) = let val+ ~FontTextMetrics(table,arena,cursor)=m
  val ()=bufn_free(arena) in bufn_free(table) end
fun word{s,f:nat | s < 32768; f < 13}(t: !BufN(1703936),slot: int(s),field: int(f)): int =
  bufn_get32(t,13*slot+field)
fun find{n,i:nat | i+n <= 32768} .<n>. (left: int(n),table: !BufN(1703936),arena: !BufN(2097152),b: !Buf,
  k: FontTextMetricKey,i: int(i)): Option_vt(natLt(32768)) =
  if left = 0 then None_vt() else
    if font_text_metric_matches(table,arena,b,k,i) then Some_vt(i)
    else find(left-1,table,arena,b,k,i+1)
implement font_text_metrics_lookup(m,f,b,n,px) =
  if ilt(n,0) orelse igt(n,buf_len(b)) then None_vt() else let
    val+ FontTextMetrics(table,arena,cursor)=m val k=font_text_metric_key(f,b,n,px)
  in case+ find(4,table,arena,b,k,4*k.bucket) of
    | ~Some_vt(i) => Some_vt(word(table,i,8))
    | ~None_vt() => let val ()=trace(k) in None_vt() end end
fun record(t: !BufN(1703936),slot: natLt(32768),k: FontTextMetricKey,offset: int,value: int): void = let
  val ()=bufn_set32(t,13*slot+1,offset) val ()=bufn_set32(t,13*slot+2,k.length)
  val ()=bufn_set32(t,13*slot+3,k.px) val ()=bufn_set32(t,13*slot+4,k.primaryGeneration)
  val ()=bufn_set32(t,13*slot+5,k.fallbackGeneration) val ()=bufn_set32(t,13*slot+6,k.primary)
  val ()=bufn_set32(t,13*slot+7,k.fallback) val ()=bufn_set32(t,13*slot+8,value)
  val ()=bufn_set32(t,13*slot+9,k.symbol) val ()=bufn_set32(t,13*slot+10,k.symbolGeneration)
  val ()=bufn_set32(t,13*slot+11,k.emoji) val ()=bufn_set32(t,13*slot+12,k.emojiGeneration)
in bufn_set32(t,13*slot,1) end
(* false when a byte lies past the logical length of b (buf_peek reports ~1): nothing is then recorded. *)
fun copy{n,o,i:nat | o+i+n <= 2097152} .<n>. (left: int(n),arena: !BufN(2097152),b: !Buf,offset: int(o),i: int(i)): bool =
  if left = 0 then true else let val v=buf_peek(b,i)
  in if v < 0 then false else let val ()=bufn_set(arena,offset+i,v) in copy(left-1,arena,b,offset,i+1) end end
fun vacant{n,i:nat | i+n <= 32768} .<n>. (left: int(n),table: !BufN(1703936),i: int(i),victim: natLt(32768)): natLt(32768) =
  if left = 0 then victim else if ieq(word(table,i,0),0) then i else vacant(left-1,table,i+1,victim)
(* The rotating victim is the first way plus cursor mod 4, parsed once into 0..3. *)
fun victim_of{b:nat | b + 4 <= 32768}(base: int(b),cursor: int): natLt(32768) = let val r=airlock_int(imod(cursor,4))
in if r >= 0 then (if r < 4 then base+r else base) else base end
fun admission(t: !BufN(1703936),arena: !BufN(2097152),b: !Buf,k: FontTextMetricKey,cursor: int): natLt(32768) = let
  val base=4*k.bucket
in case+ find(4,t,arena,b,k,base) of
    | ~Some_vt(i) => i | ~None_vt() => vacant(4,t,base,victim_of(base,cursor)) end
fun zeroed(t: BufN(1703936)): BufN(1703936) = let
  var raw: Buf=buf_index_close(t) val ()=buf_zero(raw)
  val [c:int] reopened=buf_index_open(raw)
in if bufn_capacity(reopened) = 1703936 then reopened else let
    val ()=bufn_free(reopened) in bufn_make(1703936) end end
fun refreshed(fits: bool,t: BufN(1703936)): BufN(1703936) = if fits then zeroed(t) else t
(* The write start is parsed once: start + n stays inside the 2 MiB arena, else the table restarts at 0. *)
fun start_of{n:nat | n <= 2097152}(cursor: int,n: int(n)): [s:nat | s + n <= 2097152] int(s) = let val c=airlock_int(cursor)
in if c >= 0 then (if c + n <= 2097152 then c else 0) else 0 end
fun insert_at{n:nat | n <= 2097152}(m: &FontTextMetrics >> FontTextMetrics,f: !Font,b: !Buf,n: int(n),px: int,value: int): void = let
  val+ ~FontTextMetrics(table0,arena,cursor)=m
  val fits=igt(cursor,isub(2097152,n))
  val table=refreshed(fits,table0)
  val start=start_of(cursor,n)
  val k=font_text_metric_key(f,b,n,px) val copied=copy(n,arena,b,start,0)
in if copied then let
    val target=admission(table,arena,b,k,start)
    val ()=record(table,target,k,start,value) val ()=m := FontTextMetrics(table,arena,iadd(start,n))
  in () end else m := FontTextMetrics(table,arena,start) end
implement font_text_metrics_insert(m,f,b,n,px,value) =
  if ige(n,0) andalso ile(n,buf_len(b)) andalso ile(n,2097152) andalso ige(value,0) then let val x=airlock_int(n)
  in if x >= 0 then (if x <= 2097152 then insert_at(m,f,b,x,px,value) else ()) else () end else ()
