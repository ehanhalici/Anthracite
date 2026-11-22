#include "data_text/script/script_items_internal.hats"
#include "data_text/unicode/buf_view.hats"
(* invariant: the bounds field marks a boundary at the end of the text *)
fun script_cluster_failed(): int = anth_die_int()
fun finish{n:nat} .<n>. (left: int(n),bounds: &Buf >> _,index: int): int =
  if left = 0 then script_cluster_failed() else if ieq(field_get(bounds,index),1) then index
  else finish(left-1,bounds,iadd(index,1))
fun representative{n:nat} .<n>. (left: int(n),data: !ScriptData,text: !ScalarText,index: int,saved: ScriptSet): ScriptSet =
  if left = 0 then saved else let val set=script_data_set(data,scalar_value(text,index))
    val ordinary=ieq(set.script.code,SCRIPT_COMMON) orelse ieq(set.script.code,SCRIPT_INHERITED)
  in if not(ordinary) then set else let val next=if script_items_wild(saved) andalso not(script_items_wild(set)) then set else saved
    in representative(left-1,data,text,iadd(index,1),next) end end
implement script_items_cluster(data,text,w,start) = let
  val endpos=(case+ w of | @ScriptItemsWorkspace(output,bounds,stack,heads,candidates,n) =>
    let val e=finish(airlock_nat(isub(n,start)),bounds,iadd(start,1)) prval () = fold@(w) in e end)
  val base=script_data_set(data,scalar_value(text,start))
  val set=representative(airlock_nat(isub(endpos,start)),data,text,start,base)
in @{first=start,finish=endpos,set=set} end
