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

(* lookup comes from the font and at from the cursor table; both are checked once
   (airlock_below stops on a violation, as the byte-offset accessors did). *)
fun edges {c1,c2,c3,l,m,n:nat | 4*l <= c1; 4*l <= c2; 4*m <= c3} .<n>. (n: int(n),b: !Buf,f: OtFeatureInfo,lookups: int(l),
  cursors: !BufN(c1),seen: !BufN(c2),owners: !BufN(c3),capacity: int(m),feature: int,i: int): void =
  if n = 0 then () else let
    val lookup=airlock_below(ot_u16(b,f.span,iadd(4,imul(i,2))),lookups)
    val fresh=ine(bufn_get32(seen,lookup),iadd(feature,1))
    val at=bufn_get32(cursors,lookup)
    val ()=if fresh then let val slot=airlock_below(at,capacity) in
      (bufn_set32(owners,slot,feature);bufn_set32(cursors,lookup,iadd(at,1))) end else ()
    val ()=bufn_set32(seen,lookup,iadd(feature,1))
  in edges(n-1,b,f,lookups,cursors,seen,owners,capacity,feature,iadd(i,1)) end

(* Feature i < f holds from the invariant i + n = f. *)
fun features {c1,c2,c3,cs,l,m,f,i,n:nat | 4*l <= c1; 4*l <= c2; 4*m <= c3; i+n == f; f <= cs} .<n>. (n: int(n),b: !Buf,
  info: OtLayoutInfo,selected: !BufN(cs),all: int(f),lookups: int(l),cursors: !BufN(c1),seen: !BufN(c2),owners: !BufN(c3),
  capacity: int(m),i: int(i)): void =
  if n = 0 then () else let
    val ()=if ieq(bufn_get(selected,i),0) then () else let val f=ot_feature_at(b,info,i) in
      edges(airlock_nat(f.count),b,f,lookups,cursors,seen,owners,capacity,i,0) end
  in features(n-1,b,info,selected,all,lookups,cursors,seen,owners,capacity,i+1) end
implement ot_plan_fill(b,info,selected,lookups,cursors,seen,owners,capacity) = let
  val+ OtFeatureSelection(flags,f)=selected
in features(f,b,info,flags,f,lookups,cursors,seen,owners,capacity,0) end
