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
staload "data_font/opentype/layout/ot_layout_plan_work.sats"

(* lookup is read from the font; the tables hold one word per lookup index, so it is
   parsed once against the lookup count. A feature naming a lookup outside the table
   answers ~1 (a total is never negative); ot_plan_count_edges passes it on and the plan
   builder rejects the table. *)
fun edges {c1,c2,l,n:nat | 4*l <= c1; 4*l <= c2} .<n>. (n: int(n),b: !Buf,f: OtFeatureInfo,lookups: int(l),
  counts: !BufN(c1),seen: !BufN(c2),feature: int,i: int,total: int): int =
  if n = 0 then total else let
    val lookup=airlock_int(ot_u16(b,f.span,iadd(4,imul(i,2))))
  in if lookup >= 0 then (if lookup < lookups then let
      val stamp=iadd(feature,1)
      val fresh=ine(bufn_get32(seen,lookup),stamp)
      val ()=if fresh then bufn_set32(counts,lookup,iadd(bufn_get32(counts,lookup),1)) else ()
      val ()=bufn_set32(seen,lookup,stamp)
    in edges(n-1,b,f,lookups,counts,seen,feature,iadd(i,1),iadd(total,if fresh then 1 else 0)) end
    else ~1) else ~1 end

(* Feature i < f holds from the invariant i + n = f. *)
fun features {c1,c2,cs,l,f,i,n:nat | 4*l <= c1; 4*l <= c2; i+n == f; f <= cs} .<n>. (n: int(n),b: !Buf,info: OtLayoutInfo,
  selected: !BufN(cs),all: int(f),lookups: int(l),counts: !BufN(c1),seen: !BufN(c2),i: int(i),total: int): int =
  if n = 0 then total else let
    val next=if ieq(bufn_get(selected,i),0) then total else let val f=ot_feature_at(b,info,i)
      val n=airlock_int(f.count) in
      if n >= 0 then edges(n,b,f,lookups,counts,seen,i,0,total)
      else let val ()=println! ("event=ot_plan_counts status=rejected reason=negative_lookup_count") in ~1 end end
  in if ilt(next,0) then ~1 else features(n-1,b,info,selected,all,lookups,counts,seen,i+1,next) end

implement ot_plan_count_edges(b,info,selected,lookups,counts,seen) = let
  val+ OtFeatureSelection(flags,f)=selected
  val total=airlock_int(features(f,b,info,flags,f,lookups,counts,seen,0,0))
in if total >= 0 then total else ~1 end

(* offsets[i] for i <= l, counts[i] for i < l: i + r = l. *)
fun prefixes {c1,c2,l,i,r:nat | 4*l <= c1; 4*(l+1) <= c2; i+r == l} .<r>. (r: int(r),counts: !BufN(c1),offsets: !BufN(c2),all: int(l),
  i: int(i),total: int): int = let
  val ()=bufn_set32(offsets,i,total)
in if r = 0 then total else prefixes(r-1,counts,offsets,all,i+1,iadd(total,bufn_get32(counts,i))) end
implement ot_plan_prefix(counts,offsets,n) = let val total=airlock_int(prefixes(n,counts,offsets,n,0,0)) in
  if total >= 0 then total else ~1 end
