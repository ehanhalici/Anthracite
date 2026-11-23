#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"
staload "data_font/opentype/substitution/gsub_ligature_info.sats"
fun missing(): GsubLigatureResult = @{matched=false,glyph=0,components=0,rule=0}
(* Reads input[s+i], i < n, inside the c bytes: 4*(s+i+n) <= c. *)
fun components {n,i,s,c:nat | 4*(s+i+n) <= c} .<n>. (n: int(n),b: !Buf,sp: OtSpan,input: !BufN(c),start: int(s),i: int(i),remaining: &int >> _): GsubLigatureMatchStatus =
  if n = 0 then LigatureHit() else if ile(remaining,0) then LigatureBudget() else let
    val ()=remaining := isub(remaining,1)
  in if ine(ot_u16(b,sp,iadd(4,imul(i,2))),bufn_get32(input,start+i)) then LigatureMiss()
    else components(n-1,b,sp,input,start,i+1,remaining) end
(* The rule's size comes from the font: it is parsed once against the column (s + size <= k, size >= 1). *)
fun checked {c,k,s:nat | s < k; 4*k <= c}(b: !Buf,sp: OtSpan,input: !BufN(c),count: int(k),start: int(s),size: int,remaining: &int >> _): GsubLigatureMatchStatus = let
  val z=airlock_int(size)
in if z < 1 then LigatureMiss() else if z > count-start then LigatureMiss()
  else components(z-1,b,sp,input,start+1,0,remaining) end
fun rules {n:nat}{c,k,s:nat | s < k; 4*k <= c} .<n>. (n: int(n),b: !Buf,set: OtSpan,input: !BufN(c),count: int(k),start: int(s),index: int,remaining: &int >> _): GsubLigatureMatch =
  if n = 0 then @{status=LigatureMiss(),result=missing()} else if ile(remaining,0) then @{status=LigatureBudget(),result=missing()} else let
    val ()=remaining := isub(remaining,1)
    val child=gsub_ligature_rule(b,set,index)
    val size=ot_u16(b,child.span,2)
  in case+ checked(b,child.span,input,count,start,size,remaining) of
    | LigatureHit() => @{status=LigatureHit(),result= @{matched=true,glyph=ot_u16(b,child.span,0),components=size,rule=index}}
    | LigatureBudget() => @{status=LigatureBudget(),result=missing()}
    | LigatureMiss() => rules(n-1,b,set,input,count,start,iadd(index,1),remaining) end
fun looked {c,k,s:nat | s < k; 4*k <= c}(b: !Buf,info: GsubLigatureInfo,input: !BufN(c),count: int(k),start: int(s),remaining: &int >> _): GsubLigatureMatch = let
  val index=ot_coverage_index(b,info.coverage,bufn_get32(input,start))
in if not(index.found) then @{status=LigatureMiss(),result=missing()} else let val child=gsub_ligature_set(b,info,index.index)
  val n=airlock_int(ot_u16(b,child.span,0)) in
  (* A validated table never reaches this branch; the guard is a logged defensive miss. *)
  if n < 0 then let val ()=println!("event=ligature_match status=rejected reason=negative_rule_count")
    in @{status=LigatureMiss(),result=missing()} end
  else rules(n,b,child.span,input,count,start,0,remaining) end end
(* count and start are parsed once against the column: a window that does not fit it is a miss. *)
implement gsub_ligature_info_query(b,info,input,count,start,remaining) = let
  val k=airlock_int(count) and s=airlock_int(start)
in if k < 0 then @{status=LigatureMiss(),result=missing()} else if s < 0 then @{status=LigatureMiss(),result=missing()}
  else if s >= k then @{status=LigatureMiss(),result=missing()}
  else if 4*k <= bufn_capacity(input) then looked(b,info,input,k,s,remaining)
  else @{status=LigatureMiss(),result=missing()} end
implement gsub_ligatures_query(b,table,input,count,start,remaining) = let val+ GsubLigatures(info)=table
in gsub_ligature_info_query(b,info,input,count,start,remaining) end
implement gsub_ligatures_match(b,table,input,count,start) = let var remaining: int=OT_LIGATURE_MATCH_BUDGET
  val query=gsub_ligatures_query(b,table,input,count,start,remaining)
in case+ query.status of | LigatureHit() => query.result | LigatureMiss() => query.result
  | LigatureBudget() => missing() end
implement gsub_ligatures_dispose(table) = let val+ ~GsubLigatures(info)=table in () end
