#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/source/text_source.sats"
staload "data_text/bidi/bidi_line.sats"
staload "text/bidi/bidi_fixture.sats"
#include "text/bidi/bidi_probe.hats"
fun levels {w:nat}{n:nat} .<n>. (
  n: int(n), source: !Buf, p: int, finish: int, work: !BidiWorkOf(w), i: int, errors: int
): int = if ige(text_skip_space(source,p,finish),finish) then
    iadd(errors,if ieq(i,bidi_count(work)) then 0 else 1)
  else if n = 0 then iadd(errors,1) else let
    var next: int = text_skip_space(source,p,finish)
    val removed = text_token_is(source,next,iadd(next,1),"x")
    val expected = if removed then let val () = next := iadd(next,1) in ~1 end
      else bidi_fixture_decimal(source,next,finish)
    val error = if removed then 0 else if ieq(expected,probe_level(work,i)) then 0 else 1
  in levels(n-1,source,next,finish,work,iadd(i,1),iadd(errors,error)) end

fun levels_checked {w:nat}(count: int,source: !Buf,start: int,finish: int,work: !BidiWorkOf(w)): int = let
  val n=airlock_int(count) in if n >= 0 then levels(n,source,start,finish,work,0,0) else 1 end
implement bidi_fixture_check_levels(source,start,finish,work) = test_errors_nat(
  levels_checked(iadd(isub(finish,start),1),source,start,finish,work))

fun indices {n:nat} .<n>. (
  n: int(n), source: !Buf, p: int, finish: int, order: !BidiOrder, i: int, errors: int
): int = if ige(text_skip_space(source,p,finish),finish) then
    iadd(errors,if ieq(i,bidi_order_count(order)) then 0 else 1)
  else if n = 0 then iadd(errors,1) else let
    var next: int = p
    val expected = bidi_fixture_decimal(source,next,finish)
    val error = if ilt(i,bidi_order_count(order)) andalso ieq(expected,probe_order(order,i)) then 0 else 1
  in indices(n-1,source,next,finish,order,iadd(i,1),iadd(errors,error)) end

fun indices_checked(count: int,source: !Buf,start: int,finish: int,order: !BidiOrder): int = let
  val n=airlock_int(count) in if n >= 0 then indices(n,source,start,finish,order,0,0) else 1 end
implement bidi_fixture_check_order(source,start,finish,order) = test_errors_nat(
  indices_checked(iadd(isub(finish,start),1),source,start,finish,order))
