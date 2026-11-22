#include "data_font/text/font_text_internal.hats"
(* Invariant: cache chains are bounded by MAX_REC_FUEL entries; a linear tail cannot be dropped silently. *)
fun release_exhausted(slot: Option_vt(FontTextCache)): void = let val ()=anth_die_drop(slot) in anth_die_void() end
fun release{n:nat} .<n>. (fuel: int(n),slot: Option_vt(FontTextCache)): void =
  if fuel > 0 then case+ slot of
    | ~None_vt() => ()
    | ~Some_vt(cache) => let val+ ~FontTextCache(key,layout,px,tail)=cache
      val ()=font_span_dispose(layout) val ()=buf_free(key)
    in release(fuel-1,tail) end
  else release_exhausted(slot)
implement font_text_cache_release(slot) = release(airlock_nat(MAX_REC_FUEL),slot)
(* In place: keeps the first count entries that fit the byte budget, releases the rest.
   count is the measure: the walk ends at the entry where it reaches zero. *)
fun retain{n:nat} .<n>. (left: int(n),slot: &Option_vt(FontTextCache) >> _,budget: int): void =
  case+ slot of
  | None_vt() => ()
  | @Some_vt(cache) => let val+ @FontTextCache(key,layout,px,tail)=cache val size=buf_len(key) in
    if left = 0 then let
      prval ()=fold@(cache) prval ()=fold@(slot) val old=slot val ()=slot := None_vt()
    in font_text_cache_release(old) end
    else if igt(size,budget) then let
      prval ()=fold@(cache) prval ()=fold@(slot) val old=slot val ()=slot := None_vt()
    in font_text_cache_release(old) end
    else let val ()=retain(left-1,tail,isub(budget,size)) prval ()=fold@(cache) prval ()=fold@(slot) in () end end
implement font_text_cache_retain(slot,count,budget) = let
  var cells=slot val ()=retain(airlock_nat(imax(0,count)),cells,budget)
in cells end
