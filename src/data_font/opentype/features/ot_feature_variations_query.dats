#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_features.sats"
staload "data_font/opentype/features/ot_feature_variations_types.sats"
staload "data_font/opentype/features/ot_feature_variations.sats"

fun missing_child(): OtChild =
  @{kind=ChildMissing(), span= @{offset=0, length=0}}

(* The records lie inside the span (8 + 8*count <= length): each is a proven read. *)
fun find_active {n,o,l,c,m,i:nat | o + l <= n; 8 + 8*c <= l; i + m == c} .<m>. (
  m: int(m), b: !BufN(n), span: OtSpanAt(o,l), count: int(c), coords: !Buf, axisCount: int, i: int(i)
): OtChild =
  if m = 0 then missing_child() else let
    val csetOff = ot_u32n(b, span, 8 + 8*i)
    val substOff = ot_u32n(b, span, 8 + 8*i + 4)
    val cset = ot_child_n{n,o,l}(span, csetOff, 8 + 8*count)
  in if ot_condition_set_eval_n(b, cset, coords, axisCount)
    then let val c = ot_child_n{n,o,l}(span, substOff, 8 + 8*count) in @{kind=c.kind, span=c.span} end
    else find_active(m - 1, b, span, count, coords, axisCount, i + 1) end

(* The descriptor is bound to the image once per query; a validated one always binds, one that
   does not is logged and has no active substitution. *)
fun active_bound {n:nat} (b: !BufN(n), vinfo: OtFeatureVariationsInfo, coords: !Buf, axisCount: int): OtChild = let
  val s = ot_span_lift(vinfo.span)
  val count = airlock_int(vinfo.count)
in if not(ot_span_in(bufn_len(b), s)) then unbound()
  else if count < 0 then unbound()
  else if 8 + 8*count > s.length then unbound()
  else find_active(count, b, s, count, coords, axisCount, 0) end
and unbound(): OtChild = let
  val () = println!("event=feature_variations status=rejected reason=descriptor_outside_image")
in missing_child() end

implement ot_feature_variations_active_subst(b, vinfo, coords, axisCount) = let
  val () = buf_index_borrow(b)
  val r = active_bound(b, vinfo, coords, axisCount)
  val () = buf_unindex_borrow(b)
in r end

fun subst_feature(
  b: !Buf, subst: OtChild, index: int, fallback: OtFeatureInfo
): OtFeatureInfo = case+ subst.kind of
  | ChildPresent() => let
      val alt = ot_feature_table_subst_find(b, subst.span, index)
    in case+ alt.kind of
      | ChildPresent() => ot_feature_info(b, alt.span)
      | ChildMissing() => fallback | ChildInvalid() => fallback end
  | ChildMissing() => fallback | ChildInvalid() => fallback

implement ot_feature_at_with_variations(b, info, featureIndex, coords, axisCount) = let
  val base = ot_feature_at(b, info, featureIndex)
in case+ info.variations.kind of
  | ChildPresent() => (case+ ot_feature_variations_parse(b, info.variations.span) of
    | ~FeatureVariationsAccepted(vinfo) => let
        val active = ot_feature_variations_active_subst(b, vinfo, coords, axisCount)
      in subst_feature(b, active, featureIndex, base) end
    | ~FeatureVariationsRejected(_) => base)
  | ChildMissing() => base | ChildInvalid() => base end
