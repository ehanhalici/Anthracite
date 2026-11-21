(* Automatic face-registry allocation. IDs are strictly increasing positive
   integers and never repeat, so live faces cannot collide and disposed faces
   cannot cause ABA reuse. Exhaustion is a deterministic typed abort. *)
%{#
#include "data_font/resources/font_registry.cats"
%}

staload "data_font/resources/font.sats"
fun font_registry_next(): int
fun font_registry_id(f: !Font): int
fun font_registry_load(): int = "ext#anth_font_registry_load"
fun font_registry_store(v: int): void = "ext#anth_font_registry_store"
(* Process-wide face source id; worker fonts reload when it changes. *)
fun font_source_next(): int = "mac#anth_font_source_next"
