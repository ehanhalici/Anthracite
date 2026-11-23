staload "mem.sats"
staload "data_font/resources/font.sats"
(* The table holds 32768 slots of 11 words (44 bytes each): 1441792 bytes; the arena is 2 MiB.
   Both capacities are static, so a slot below 32768 and an arena range inside 2097152
   are proven by the type checker. *)
datavtype FontTextMetrics = FontTextMetrics of (BufN(1441792),BufN(2097152),int)
(* bucket is the hash reduced modulo 8192; its four ways are the slots 4*bucket .. 4*bucket+3. *)
typedef FontTextMetricKey = @{length=int,px=int,primary=int,fallback=int,symbol=int,primaryGeneration=int,fallbackGeneration=int,symbolGeneration=int,bucket=natLt(8192)}
fun font_text_metrics_make(): FontTextMetrics
fun font_text_metrics_dispose(m: FontTextMetrics): void
fun font_text_metrics_lookup(m: !FontTextMetrics,f: !Font,b: !Buf,n: int,px: int): Option_vt(int)
fun font_text_metrics_insert(m: &FontTextMetrics >> FontTextMetrics,f: !Font,b: !Buf,n: int,px: int,value: int): void
fun font_text_metric_key(f: !Font,b: !Buf,n: int,px: int): FontTextMetricKey
fun font_text_metric_matches(table: !BufN(1441792),arena: !BufN(2097152),b: !Buf,key: FontTextMetricKey,slot: natLt(32768)): bool
