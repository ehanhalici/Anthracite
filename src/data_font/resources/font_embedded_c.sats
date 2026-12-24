(* C boundary of the build-generated embedded font table. Staloaded only by
   font_embedded.dats; font_embedded.sats is the typed public interface. *)

%{#
#include "anthracite_embedded_fonts.h"
#include "data_font/resources/font_embedded.cats"
%}

(* The table holds the faces first, then the other files (cmake/EmbeddedFonts.cmake). *)
fun embedded_total_c():<> int = "mac#anth_embedded_font_total"

macdef EMBEDDED_FACES = $extval(int, "ANTHRACITE_EMBEDDED_FACE_COUNT")

(* The table's reference and name strings are NUL-terminated C strings: a string of some length. *)
fun embedded_ref_at_c(index: int):<> [n:nat] string(n) = "mac#anth_embedded_font_ref_at"
fun embedded_name_at_c(index: int):<> [n:nat] string(n) = "mac#anth_embedded_font_name_at"
fun embedded_begin_at_c(index: int):<> ptr = "mac#anth_embedded_font_begin_at"
fun embedded_bytes_at_c(index: int):<> int = "mac#anth_embedded_font_bytes_at"
fun embedded_default_c():<> string = "mac#anth_embedded_font_default"
fun embedded_has_prefix_c(path: string):<> bool = "mac#anth_embedded_font_has_prefix"
