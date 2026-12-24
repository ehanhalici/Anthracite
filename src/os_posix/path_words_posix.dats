#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "os/path_words.sats"

implement settings_variable() = "HOME"

implement settings_folder() = ".config"

(* A '\' is a letter of a name like any other. *)
implement path_as_written(path) = ()
