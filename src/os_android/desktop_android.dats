(* os/desktop.sats over the Java side of the program (os_android/java_side.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "mem.sats"
staload "os/cstr.sats"
staload "os/desktop.sats"
staload "os/process.sats"
staload "os_android/java_side.sats"

fn asked(what: JavaAsk, words: string):<1> void = let
    var text: Buf = buf_make(64)
    val () = buf_push_cstr(text, words)
    val () = java_ask(what, text)
in
    buf_free(text)
end

implement open_link(url) =
    if cstr_is_empty(url) then
        ()
    else
        asked(AskLink(), url)

(* The faces the program carries in itself are all it needs. *)
implement mono_font_file(dst, n) = false

implement arabic_font_file(dst, n) = false

(* ---- The folder of the notes ---- *)

implement own_notes_folder() = environment_value("ANTHRACITE_ANDROID_NOTES")

implement has_folder_dialog() = true

implement folder_ask(folder) = asked(AskFolder(), folder)

(* Java says when the program starts whether it is let into the storage all apps share: when that is taken back, Android
   ends the program. *)
implement folder_is_refused(folder) = let
    val refused = environment_value("ANTHRACITE_ANDROID_REFUSED")
in
    if stropt_is_none(refused) then
        false
    else let
        var path: Buf = buf_make(64)
        val () = buf_push_cstr(path, folder)
        val below = buf_has_str_at(path, 0, stropt_unsome(refused))
        val () = buf_free(path)
    in
        below
    end
end
