(* os/desktop.sats over the shell of Windows. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "foundation/arith.sats"
staload "os/cstr.sats"
staload "os/desktop.sats"
staload "os/diag.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os_win/desktop_c.sats"
staload "os_win/desktop_link.sats"
staload "os_win/files_path.sats"
staload "os_win/files_text.sats"
staload "os_win/wide_room.sats"

(* ---- Links -------------------------------------------------------------------------------- *)

fn shell_opened_at{o:nat | o < WIDE_ROOM_UNITS}(room: &WideRoom, o: int(o)):<!wrt> void = let
    (* what the shell answers tells of the program that was started, not of the page *)
    val _ = os_shell_open{..}{o}(
        view@ room | the_null_ptr,
        the_null_ptr,
        ptr_add<usint>(addr@ room, o),
        the_null_ptr,
        the_null_ptr,
        SW_SHOWNORMAL
    )
in
end

fn shell_opened(url: string):<!wrt> void = let
    var room: WideRoom?
    val () = array_initize_elt<usint>(room, i2sz(WIDE_ROOM_UNITS), g0int2uint_int_usint(0))
    val start = wide_text_put(room, url)
in
    if start < 0 then
        log_warn("desktop", "link_refused", "no_utf8")
    else
        shell_opened_at(room, start)
end

implement open_link(url) =
    if cstr_is_empty(url) then
        ()
    else
        case+ link_kind(url) of
        | LinkOutside() => shell_opened(url)
        | LinkRefused() => log_warn("desktop", "link_refused", url)

(* ---- Fonts -------------------------------------------------------------------------------- *)

(* The folder is the value of a variable and what follows it. *)
typedef FontFolder = @{
    variable = string,
    below = string
}

(* The fonts of the system, and those a person installed for themselves. *)
fn system_fonts():<> FontFolder = @{variable = "WINDIR", below = "/Fonts/"}

fn own_fonts():<> FontFolder = @{variable = "LOCALAPPDATA", below = "/Microsoft/Windows/Fonts/"}

(* The path of the file in the folder, when it is there. *)
fn font_in{c,n:nat | n <= c}(
    folder: FontFolder,
    file: string,
    dst: !BufN(c),
    n: int(n)
):<1> bool = let
    val start = environment_value(folder.variable)
in
    if stropt_is_some(start) then let
        var path: Buf = buf_make(256)
        val () = buf_push_cstr(path, stropt_unsome(start))
        val () = path_from_system(path)
        val () = buf_push_cstr(path, folder.below)
        val () = buf_push_cstr(path, file)
        val () = buf_terminate(path)
        val told = (
            if file_size(buf_cstr(path)) > 0 then
                text_into(path, dst, n)
            else
                false
        ): bool
        val () = buf_free(path)
    in
        told
    end else
        false
end

fn font_told{c,n:nat | n <= c}(file: string, dst: !BufN(c), n: int(n)):<1> bool =
    if font_in(system_fonts(), file, dst, n) then
        true
    else
        font_in(own_fonts(), file, dst, n)

(* The files are looked for by the names Windows and its own programs give them: the first is on every Windows 11, the next on
   every Windows there is. *)
implement mono_font_file(dst, n) =
    if font_told("CascadiaMono.ttf", dst, n) then
        true
    else if font_told("consola.ttf", dst, n) then
        true
    else
        font_told("cour.ttf", dst, n)

implement arabic_font_file(dst, n) =
    if font_told("segoeui.ttf", dst, n) then
        true
    else if font_told("tahoma.ttf", dst, n) then
        true
    else
        font_told("arial.ttf", dst, n)

(* ---- The folder of the notes ---- *)

(* A program reaches every folder of its user, and none is its own. *)
implement own_notes_folder() = stropt_none()

implement has_folder_dialog() = false

implement folder_ask(folder) = ()

implement folder_is_refused(folder) = false
