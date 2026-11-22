#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Initial allocation policy; capacities are measured in bytes. *)
macdef UNICODE_ROWS_SORT_COUNTERS_INITIAL_BYTES = 1024
macdef WORD_ROWS_SORT_COUNTERS_INITIAL_BYTES = 1024

staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/unicode/unicode_sort.sats"

fun digit(rows: !Buf, i: int, width: int, column: int, divisor: int): int =
  imod(idiv(buf_get32(rows,iadd(imul(i,width),column)),divisor),256)

(* 256 counters of one word: 1024 bytes, so every key is a proven slot. *)
viewtypedef Counters = BufN(1024)
fun slot(key: int): [k:nat | k < 256] int(k) = airlock_below(key,256)
fun zero_counters{i:nat | i <= 256} .<256-i>. (counters: !Counters, i: int(i)): void =
  if i < 256 then let val () = bufn_set32(counters,i,0) in zero_counters(counters,i+1) end else ()
fun count_keys {n:nat} .<n>. (
  n: int(n), rows: !Buf, counters: !Counters, i: int, width: int, column: int, divisor: int
): void = if n = 0 then () else let
  val key = digit(rows,i,width,column,divisor)
  val at = slot(key)
  val () = bufn_set32(counters,at,iadd(bufn_get32(counters,at),1))
in count_keys(n-1,rows,counters,iadd(i,1),width,column,divisor) end

fun prefixes {n:nat}{i:nat | i + n <= 256} .<n>. (n: int(n), counters: !Counters, i: int(i), total: int): void =
  if n = 0 then () else let
    val size = bufn_get32(counters,i)
    val () = bufn_set32(counters,i,total)
  in prefixes(n-1,counters,i+1,iadd(total,size)) end

fun copy_row {n:nat} .<n>. (n: int(n), source: !Buf, output: !Buf, from: int, to: int): void =
  if n = 0 then () else let
    val () = buf_set32(output,to,buf_get32(source,from))
  in copy_row(n-1,source,output,iadd(from,1),iadd(to,1)) end

fun scatter {n:nat} .<n>. (
  n: int(n), source: !Buf, output: !Buf, counters: !Counters, i: int, width: int, column: int, divisor: int
): void = if n = 0 then () else let
  val key = digit(source,i,width,column,divisor)
  val at = slot(key)
  val target = bufn_get32(counters,at)
  val () = copy_row(airlock_nat(width),source,output,imul(i,width),imul(target,width))
  val () = bufn_set32(counters,at,iadd(target,1))
in scatter(n-1,source,output,counters,iadd(i,1),width,column,divisor) end

fun radix_round(source: !Buf, output: !Buf, counters: !Counters, count: int, width: int, column: int, divisor: int): void = let
  val () = zero_counters(counters,0)
  val () = count_keys(airlock_nat(count),source,counters,0,width,column,divisor)
  val () = prefixes(256,counters,0,0)
in scatter(airlock_nat(count),source,output,counters,0,width,column,divisor) end

implement unicode_rows_sort(rows,count,width,column) = let
  val scratch = buf_make(imul(imul(count,width),4))
  val counters = bufn_make(1024)
  val () = radix_round(rows,scratch,counters,count,width,column,1)
  val () = radix_round(scratch,rows,counters,count,width,column,256)
  val () = radix_round(rows,scratch,counters,count,width,column,WORD16_MODULUS)
  val () = copy_row(airlock_nat(imul(count,width)),scratch,rows,0,0)
  val () = buf_free(scratch)
in bufn_free(counters) end

implement word_rows_sort(rows,count,width,column) = let
  val scratch=buf_make(imul(imul(count,width),4))
  val counters=bufn_make(1024)
  val ()=radix_round(rows,scratch,counters,count,width,column,1)
  val ()=radix_round(scratch,rows,counters,count,width,column,256)
  val ()=radix_round(rows,scratch,counters,count,width,column,WORD16_MODULUS)
  val ()=radix_round(scratch,rows,counters,count,width,column,16777216)
  val ()=buf_free(scratch)
in bufn_free(counters) end
