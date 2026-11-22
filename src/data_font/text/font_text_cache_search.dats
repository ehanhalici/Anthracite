#include "data_font/text/font_text_internal.hats"
fun search_exhausted(): int = anth_die_int()
fun locate{n:nat}{a:bool} .<n>. (fuel: int(n),slot: !option_vt(FontTextCache,a),f: !Font,b: !Buf,length: int,px: int,i: int): int =
  if fuel > 0 then case+ slot of
    | None_vt() => ~1 | Some_vt(cache) =>
      if font_text_cache_matches(cache,f,b,length,px) then i else let
        val+ FontTextCache(key,layout,size,tail)=cache
      in locate(fuel-1,tail,f,b,length,px,iadd(i,1)) end
  else search_exhausted()
(* In place: unlinks the first matching entry and returns it (alone). *)
fun select{n:nat} .<n>. (fuel: int(n),slot: &Option_vt(FontTextCache) >> _,f: !Font,b: !Buf,length: int,px: int):
  Option_vt(FontTextCache) =
  if fuel > 0 then case+ slot of
    | None_vt() => None_vt()
    | @Some_vt(cache) =>
      if font_text_cache_matches(cache,f,b,length,px) then let
        prval ()=fold@(slot) val whole=slot val+ ~Some_vt(found)=whole
        val+ @FontTextCache(key,layout,size,tail)=found
        val rest=tail val ()=tail := None_vt() prval ()=fold@(found)
        val ()=slot := rest
      in Some_vt(found) end
      else let val+ @FontTextCache(key,layout,size,tail)=cache
        val found=select(fuel-1,tail,f,b,length,px) prval ()=fold@(cache) prval ()=fold@(slot)
      in found end
  else let val ()=anth_die_void() in None_vt() end
implement font_text_cache_select(slot,f,b,length,px) =
  if ilt(locate(airlock_nat(MAX_REC_FUEL),slot,f,b,length,px,0),0) then (None_vt(),slot)
  else let var cells=slot val found=select(airlock_nat(MAX_REC_FUEL),cells,f,b,length,px) in (found,cells) end
