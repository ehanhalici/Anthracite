staload "mem.sats"
staload "data_font/resources/font.sats"
(* The table holds 32768 slots of 13 words (52 bytes each): 1703936 bytes; the arena is 2 MiB.
   Both capacities are static, so a slot below 32768 and an arena range inside 2097152
   are proven by the type checker. *)
(* The last field: a miss is traced (event=metric_miss), as the shell read
   ANTHRACITE_TRACE_METRIC_MISSES when it enabled the session. *)
datavtype FontTextMetrics = FontTextMetrics of (BufN(1703936),BufN(2097152),int,bool)
(* bucket is the hash reduced modulo 8192; its four ways are the slots 4*bucket .. 4*bucket+3. *)
typedef FontTextMetricKey = @{length=int,px=int,primary=int,fallback=int,symbol=int,emoji=int,primaryGeneration=int,fallbackGeneration=int,symbolGeneration=int,emojiGeneration=int,bucket=natLt(8192)}
fun font_text_metrics_make(trace: bool): FontTextMetrics
fun font_text_metrics_dispose(m: FontTextMetrics): void
(* A lookup answers in a flat record (no box per query): @{found=true,value=v} or @{found=false,value=0}. *)
typedef FontTextMetricRead = @{found=bool,value=int}
fun font_text_metrics_lookup(m: !FontTextMetrics,f: !Font,b: !Buf,n: int,px: int): FontTextMetricRead
fun font_text_metrics_insert(m: &FontTextMetrics >> FontTextMetrics,f: !Font,b: !Buf,n: int,px: int,value: int): void
fun font_text_metric_key(f: !Font,b: !Buf,n: int,px: int): FontTextMetricKey
fun font_text_metric_matches(table: !BufN(1703936),arena: !BufN(2097152),b: !Buf,key: FontTextMetricKey,slot: natLt(32768)): bool
