#include "data_text/script/script_items_internal.hats"
#include "data_text/unicode/buf_view.hats"
(* invariant: pair slots are below the workspace stack capacity *)
fun script_pair_failed(): int = anth_die_int()
(* heads: one word per bracket slot; cleared through the indexed view, every
   word offset below 4*n <= c is proven. *)
fun clear{c:nat}{n:nat | 4*n <= c}{i:nat | 4*(i+n) <= c} .<n>. (left: int(n),heads: !BufN(c),index: int(i)): void =
  if left = 0 then () else let val ()=bufn_set32(heads,index,~1) in clear(left-1,heads,index+1) end
fun clear_view{c:nat}(heads: !BufN(c)): void = let
  val cap = bufn_capacity(heads)
  val words = airlock_nat(idiv(cap,4))
in if 4*words <= cap then clear(words,heads,0) else () end
fun clear_heads(heads: &Buf >> _): void = let
  val () = buf_index_var(heads) val () = clear_view(heads) val () = buf_unindex_var(heads)
in () end
implement script_items_pair_reset(w) = case+ w of
  | @ScriptItemsWorkspace(output,bounds,stack,heads,candidates,n) => let
      val () = clear_heads(heads) in fold@(w) end
fun push(w: !ScriptItemsWorkspace,slot: int,index: int,depth: int): ScriptPair = let
  val at=imul(depth,3)
  val () = (case+ w of
    | @ScriptItemsWorkspace(output,bounds,stack,heads,candidates,n) => let
        val previous=field_get32(heads,slot)
        val ()=field_set32(stack,at,slot) and ()=field_set32(stack,iadd(at,1),index)
        val ()=field_set32(stack,iadd(at,2),previous) and ()=field_set32(heads,slot,depth)
      in fold@(w) end)
in @{opening= ~1,depth=iadd(depth,1)} end
fun pop{n:nat} .<n>. (left: int(n),stack: &Buf >> _,heads: &Buf >> _,index: int): void =
  if left = 0 then () else let val at=imul(index,3)
    val ()=field_set32(heads,field_get32(stack,at),field_get32(stack,iadd(at,2)))
  in pop(left-1,stack,heads,isub(index,1)) end
fun close(w: !ScriptItemsWorkspace,slot: int,depth: int): ScriptPair =
  case+ w of
  | @ScriptItemsWorkspace(output,bounds,stack,heads,candidates,n) => let
      val matched=field_get32(heads,slot)
    in if ilt(matched,0) then let prval () = fold@(w) in @{opening= ~1,depth=depth} end else let
      val opening=field_get32(stack,iadd(imul(matched,3),1))
      val ()=pop(airlock_nat(isub(depth,matched)),stack,heads,isub(depth,1))
      prval () = fold@(w)
    in @{opening=opening,depth=matched} end end
implement script_items_pair(brackets,w,cp,index,depth) = let val info=bidi_bracket_info(brackets,cp)
in case+ info.kind of | NoBracket() => @{opening= ~1,depth=depth}
  | OpenBracket() => let val slot=bidi_bracket_index(brackets,bidi_bracket_canonical(info.paired))
    in if ilt(slot,0) then @{opening=script_pair_failed(),depth=depth} else push(w,slot,index,depth) end
  | CloseBracket() => let val slot=bidi_bracket_index(brackets,bidi_bracket_canonical(cp))
    in if ilt(slot,0) then @{opening=script_pair_failed(),depth=depth} else close(w,slot,depth) end end
implement script_items_pair_set(w,cluster,pair,start) = case+ w of
  | @ScriptItemsWorkspace(output,bounds,stack,heads,candidates,n) => let
      val cp = if ilt(pair.opening,0) orelse ige(pair.opening,start) then 0 else field_get32(output,pair.opening)
      prval () = fold@(w)
    in if ilt(pair.opening,0) orelse ige(pair.opening,start) then cluster.set else
      @{kind=ScriptSingleton(),script= @{code=cp},offset=0,count=1} end
