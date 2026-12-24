#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "os/path_words.sats"
staload "os_win/files_path.sats"

(* The folder Windows gives a person's settings that go with them from machine to machine: a program has its own
   folder right in it. *)
implement settings_variable() = "APPDATA"

implement settings_folder() = ""

implement path_as_written(path) = path_from_system(path)
