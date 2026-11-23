#include "data_font/private/font_text_internal.hats"
(* In place: unlinks the first matching entry and returns it (alone); the chain keeps the others in order. *)
fun select{n:nat} .<n>. (chain: &FontTextChain(n) >> [m:nat] FontTextChain(m),f: !Font,b: !Buf,length: int,px: int):
  Option_vt(FontTextCache) = case+ chain of
  | FontTextEnd() => None_vt()
  | @FontTextLink{k}(key,layout,size,tail) =>
    if font_text_entry_matches(key,layout,size,f,b,length,px) then let
      val found_key=key and found_layout=layout and found_size=size and rest=tail
      val ()=free@{k}{0}(chain) val ()=chain := rest
    in Some_vt(FontTextCache(found_key,found_layout,found_size,FontTextEnd())) end
    else let val found=select(tail,f,b,length,px) prval ()=fold@(chain) in found end
implement font_text_cache_select(slot,f,b,length,px) = let
  val first=font_text_cache_chain(slot) var chain=first val found=select(chain,f,b,length,px)
in @(found,chain) end
