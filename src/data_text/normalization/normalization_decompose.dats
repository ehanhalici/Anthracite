#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_engine.sats"
staload "data_text/normalization/normalization_expand.sats"
staload "data_text/normalization/normalization_errors.sats"
staload "data_text/normalization/normalization_data.sats"
(* invariant: counting and emitting passes run the same pure expansion *)
fun decompose_mismatch(): int = anth_die_int()

fun decompose{n:nat}{t,c,sw:nat | 4*sw <= c; 1 <= sw} .<n>. (
  n: int(n), data: !NormalizationData, text: !ScalarText, scope: DecompositionScope,
  cols: !ScalarCols(t), t: int(t), stack: !BufN(c), sw: int(sw), i: int, output: int
): int = if n = 0 then output else let
  val cp = scalar_value(text,i)
  val span = @{start=scalar_start(text,i),finish=scalar_end(text,i)}
  val next = normalization_expand_scalar(data,scope,cp,span,cols,t,stack,sw,output)
in decompose(n-1,data,text,scope,cols,t,stack,sw,iadd(i,1),next) end

fun cols_make{n:nat}(n: int(n)): ScalarCols(n) =
  ScalarCols(bufn_make(4*n+4),bufn_make(4*n+4),bufn_make(4*n+4))

fun expand_text(data: !NormalizationData, text: !ScalarText,start: int,finish: int, scope: DecompositionScope, total: int): NormalizationExpansion = let
  val t = airlock_nat(total)
  val cols = cols_make(t)
  val h = normalization_header(data)
  val e = airlock_nat(h.expansion)
  val stack = bufn_make(4*e+4)
  val actual = decompose(airlock_span(start,finish),data,text,scope,cols,t,stack,e+1,start,0)
  val () = bufn_free(stack)
  val () = if ine(actual,total) then let val stop = decompose_mismatch() in () end else ()
in ExpandedText(NormalText(cols,t,scalar_errors(text))) end

implement normalization_decompose(data,text,scope) = normalization_decompose_range(data,text,0,scalar_count(text),scope)
implement normalization_decompose_range(data,text,start,finish,scope) =
  if ilt(start,0) orelse ilt(finish,start) orelse igt(finish,scalar_count(text)) then ExpansionRejected(NormSource())
  else let val total=normalization_expanded_count_range(data,text,start,finish,scope)
  in if ilt(total,0) then ExpansionRejected(NormLength()) else expand_text(data,text,start,finish,scope,total) end
