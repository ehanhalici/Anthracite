#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/features/ot_feature_variations_types.sats"
staload "data_font/opentype/features/ot_feature_variations.sats"

fun missing_child(): OtChild =
  @{kind=ChildMissing(), span= @{offset=0, length=0}}
fun missing_child_n {n:nat} (): OtChildOf(n) =
  @{kind=ChildMissing(), span= @{offset=0, length=0}}

(* The records lie inside the span (6 + 6*count <= length): each is a proven read. *)
fun find_subst {n,o,l,c,m,i:nat | o + l <= n; 6 + 6*c <= l; i + m == c} .<m>. (
  m: int(m), b: !BufN(n), span: OtSpanAt(o,l), count: int(c), target: int, i: int(i)
): OtChildOf(n) =
  if m = 0 then missing_child_n{n}() else let
    val fidx = ot_u16n(b, span, 6 + 6*i)
  in if ieq(fidx, target) then let
    val altOff = ot_u32n(b, span, 6 + 6*i + 2)
  in ot_child_n{n,o,l}(span, altOff, 6 + 6*count) end
  else find_subst(m - 1, b, span, count, target, i + 1) end

implement ot_feature_table_subst_find_n{n,o,l}(b, substSpan, featureIndex) =
  if substSpan.length < 6 then missing_child_n{n}()
  else if ot_u16n(b, substSpan, 0) != 1 then missing_child_n{n}()
  else let
    val count = ot_u16n(b, substSpan, 4)
  in if substSpan.length < 6 + 6*count then missing_child_n{n}()
    else find_subst(count, b, substSpan, count, featureIndex, 0) end

fun find_bound {n:nat} (b: !BufN(n), substSpan0: OtSpan, featureIndex: int): OtChild = let
  val s = ot_span_lift(substSpan0)
in if ot_span_in(bufn_len(b), s) then let val c = ot_feature_table_subst_find_n(b, s, featureIndex)
  in @{kind=c.kind, span=c.span} end else missing_child() end
implement ot_feature_table_subst_find(b, substSpan, featureIndex) = let
  val () = buf_index_borrow(b)
  val r = find_bound(b, substSpan, featureIndex)
  val () = buf_unindex_borrow(b)
in r end
