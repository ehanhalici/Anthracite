(* The unsaved copies of notes (os/files.sats vfs_path_of): files in %LOCALAPPDATA%/anthracite/unsaved, a folder of
   this user on this machine that stays when the machine is started again. Each has the name files_names.sats
   copy_name gives it. The names are those of the copies already on the disk: a change of either would lose them. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "effect/need.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os_win/files_names.sats"
staload "os_win/files_path.sats"

(* The folder of the variable, without a '/' at its end; empty when it is not set or no whole path: the copies
   go to no place that depends on where the program was started. *)
fn folder_of(name: string):<1> Buf = let
    var folder: Buf = buf_make(256)
    val value = environment_value(name)
    val () = if stropt_is_some(value) then buf_push_cstr(folder, stropt_unsome(value))
    val () = path_from_system(folder)
    val size = buf_len(folder)
    val () =
        if size > 3 then if buf_byte_is(folder, size - 1, 47) then buf_truncate(folder, size - 1)
    val usable = (
        if path_is_sound(folder) then
            path_is_whole(folder)
        else
            false
    ): bool
    val () = if not(usable) then buf_clear(folder)
in
    folder
end

(* What the variable is set to on every system: it is missing only where a program was given an environment of its own. *)
fn local_folder():<1> Buf = let
    var folder: Buf = folder_of("LOCALAPPDATA")
    val () =
        if buf_len(folder) = 0 then let
            val home = folder_of("USERPROFILE")
            val () = buf_terminate(home)
            val () =
                if buf_len(home) > 0 then let
                    val () = buf_push_cstr(folder, buf_cstr(home))
                in
                    buf_push_cstr(folder, "/AppData/Local")
                end
        in
            buf_free(home)
        end
in
    folder
end

datatype FolderRule =
    | FolderNamed
    (* made when it is not there *)
    | FolderMade

fn folder_ready(folder: !Buf, rule: FolderRule):<1> void =
    case+ rule of
    | FolderNamed() => ()
    | FolderMade() => let
            val () = buf_terminate(folder)
        in
            (* a folder already there is the usual failure, and any other shows when the copy is written *)
            effect_free(make_dir(buf_cstr(folder)))
        end

(* Empty when there is no place for it. *)
fn copies_folder(rule: FolderRule):<1> Buf = let
    var folder: Buf = local_folder()
    val () =
        if buf_len(folder) > 0 then let
            val () = buf_push_cstr(folder, "/anthracite")
            val () = folder_ready(folder, rule)
            val () = buf_push_cstr(folder, "/unsaved")
        in
            folder_ready(folder, rule)
        end
in
    folder
end

(* The whole path as a C string in a buffer of length 0. *)
fn copy_path(path: string, rule: FolderRule):<1> Buf =
    if cstr_is_empty(path) then
        buf_make(1)
    else let
        var copy: Buf = copies_folder(rule)
        val () =
            if buf_len(copy) > 0 then let
                val name = copy_name(path)
                val () = buf_push(copy, 47)
                val () = buf_push_cstr(copy, buf_cstr(name))
            in
                buf_free(name)
            end
        val () = buf_terminate(copy)
        val () = buf_clear(copy)
    in
        copy
    end

implement vfs_name_of(path) = copy_path(path, FolderNamed())

implement vfs_path_of(path) = copy_path(path, FolderMade())
