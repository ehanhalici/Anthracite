#include "data_font/text/font_text_internal.hats"
fun release_exhausted(slot: Option_vt(FontTextCache)): void = let val ()=anth_die_drop(slot) in anth_die_void() end
fun release{n:nat} .<n>. (fuel: int(n),slot: Option_vt(FontTextCache)): void =
  if fuel > 0 then case+ slot of
    | ~None_vt() => ()
    | ~Some_vt(cache) => let val+ ~FontTextCache(key,layout,px,tail)=cache
      val ()=font_span_dispose(layout) val ()=buf_free(key)
    in release(fuel-1,tail) end
  else release_exhausted(slot)
implement font_text_cache_release(slot) = release(airlock_nat(MAX_REC_FUEL),slot)
(* In place: keeps the first count entries that fit the byte budget, releases the rest. *)
fun retain{n:nat} .<n>. (fuel: int(n),slot: &Option_vt(FontTextCache) >> _,count: int,budget: int): void =
  if fuel > 0 then case+ slot of
    | None_vt() => ()
    | @Some_vt(cache) => let val+ @FontTextCache(key,layout,px,tail)=cache val size=buf_len(key) in
      if ile(count,0) orelse igt(size,budget) then let
        prval ()=fold@(cache) prval ()=fold@(slot) val old=slot val ()=slot := None_vt()
      in font_text_cache_release(old) end
      else let val ()=retain(fuel-1,tail,isub(count,1),isub(budget,size)) prval ()=fold@(cache) prval ()=fold@(slot) in () end end
  else anth_die_void()
implement font_text_cache_retain(slot,count,budget) = let
  var cells=slot val ()=retain(airlock_nat(MAX_REC_FUEL),cells,count,budget)
in cells end
