#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/text/font_text_metrics.sats"
staload "data_font/private/font_native_owner.sats"
staload "data_font/resources/font_owner.sats"
staload "data_font/atlas/font_glyph_id.sats"
(* A byte past the logical length reads as ~1 (buf_peek), so one more than the byte is a non-negative word of 0..256. *)
fun hash{n:nat} .<n>. (left: int(n),b: !Buf,i: int,h: int): int =
  if left = 0 then h else hash(left-1,b,iadd(i,1),imod(iadd(imul(h,31),iadd(buf_peek(b,i),1)),8192))
(* The hash is already reduced modulo 8192; the bucket is parsed once into its static range. *)
fun bucket_of(h: int): natLt(8192) = let val x=airlock_int(h)
in if x >= 0 then (if x < 8192 then x else 0) else 0 end
(* The lookup and the insertion refuse a negative length before they build a key, so the logged branch is a defensive fallback only. *)
fun hash_of(b: !Buf,n: int): int = let val l=airlock_int(n)
in if l >= 0 then hash(l,b,0,0) else let val ()=println! ("event=font_text_metric_key status=rejected reason=negative_length") in 0 end end
implement font_text_metric_key(f,b,n,px) = let
  val p=font_native_current(f,GlyphPrimaryFace()) val a=font_native_current(f,GlyphFallbackFace()) val y=font_native_current(f,GlyphSymbolFace()) val e=font_native_current(f,GlyphEmojiFace())
in @{length=n,px=px,primary=p.font,fallback=a.font,symbol=y.font,emoji=e.font,primaryGeneration=p.generation,
  fallbackGeneration=a.generation,symbolGeneration=y.generation,emojiGeneration=e.generation,bucket=bucket_of(hash_of(b,n))} end
(* Slot w of the table: slot < 32768 and field < 11 give word 13*slot+field < 425984. *)
fun word{s,f:nat | s < 32768; f < 13}(t: !BufN(1703936),slot: int(s),field: int(f)): int =
  bufn_get32(t,13*slot+field)
fun bytes{n,o,i:nat | o+i+n <= 2097152} .<n>. (left: int(n),arena: !BufN(2097152),b: !Buf,offset: int(o),i: int(i)): bool =
  if left = 0 then true else ieq(bufn_get(arena,offset+i),buf_peek(b,i))
    andalso bytes(left-1,arena,b,offset,i+1)
(* The stored offset is table data: one range check per record, then the arena bytes are proven. *)
fun arena_match(t: !BufN(1703936),arena: !BufN(2097152),b: !Buf,length: int,slot: natLt(32768)): bool = let
  val offset=airlock_int(word(t,slot,1)) val n=airlock_int(length)
in if offset >= 0 then (if n >= 0 then (if offset+n <= 2097152 then bytes(n,arena,b,offset,0) else false) else false) else false end
implement font_text_metric_matches(t,arena,b,k,slot) =
  ieq(word(t,slot,0),1) andalso ieq(word(t,slot,2),k.length)
  andalso ieq(word(t,slot,3),k.px) andalso ieq(word(t,slot,4),k.primaryGeneration)
  andalso ieq(word(t,slot,5),k.fallbackGeneration) andalso ieq(word(t,slot,6),k.primary)
  andalso ieq(word(t,slot,7),k.fallback) andalso ieq(word(t,slot,9),k.symbol)
  andalso ieq(word(t,slot,10),k.symbolGeneration) andalso ieq(word(t,slot,11),k.emoji)
  andalso ieq(word(t,slot,12),k.emojiGeneration)
  andalso arena_match(t,arena,b,k.length,slot)
