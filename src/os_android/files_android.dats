#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "os/process.sats"
staload "os_linux/files_place.sats"

(* Java makes the folder below that of the app and names it. Without one no copy can be written, which is logged where a
   copy is. *)
implement copies_folder() = let
    val folder = environment_value("ANTHRACITE_ANDROID_COPIES")
in
    if stropt_is_none(folder) then
        ""
    else
        stropt_unsome(folder)
end

(* Java knows which Android it is, and says so only where they may be made. *)
implement has_numbered_calls() =
    stropt_is_some(environment_value("ANTHRACITE_ANDROID_NUMBERED_CALLS"))
