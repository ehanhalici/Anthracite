#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/private/font_storage.sats"
staload "data_font/resources/font_registry.sats"

(* Registry ids count font loads from 1; the counter wraps back to 1 after 2^31-1 loads,
   as every generation counter does (ids are only compared between live fonts). *)
fun next_id(current: int): int = if ige(current,SIGNED_INT_MAX_VALUE) then 1 else iadd(current,1)

implement font_registry_next() = let
  val value=next_id(font_registry_load())
  val ()=font_registry_store(value)
in value end

implement font_registry_id(f) = f_registry(f)
