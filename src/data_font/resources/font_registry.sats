(* Automatic face-registry allocation. IDs are strictly increasing positive
   integers and never repeat, so live faces cannot collide and disposed faces
   cannot cause ABA reuse. Exhaustion is a deterministic typed abort. *)
%{#
#include "data_font/resources/font_registry.cats"
%}

staload "data_font/resources/font.sats"

(* Whether the thread's id counter read as this module writes it, or below 0: numbering then
   starts again at 1. *)
datatype RegistryCounter =
    | RegistryCounts
    | RegistryRestarted

typedef RegistryTaken = [n:pos] @{
    id = int(n),
    counter = RegistryCounter
}

(* Next id: always >= 1 (see font_registry.dats for the wrap). *)
fun font_registry_next():<1> RegistryTaken
(* The next id for a face of f; a counter found broken is reported on f. *)
fun font_registry_take(f: !Font):<1> [n:pos] int(n)
(* The id this Font took when it was opened: >= 1. *)
fun font_registry_id(f: !Font):<> [n:pos] int(n)
fun font_registry_load():<!ref> int = "ext#anth_font_registry_load"
fun font_registry_store(v: int):<!wrt> void = "ext#anth_font_registry_store"
(* Process-wide face source id; worker fonts reload when it changes. *)
fun font_source_next():<!wrt> int = "mac#anth_font_source_next"
