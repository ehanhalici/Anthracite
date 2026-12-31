(* os/desktop.sats over the programs a desktop of POSIX systems has (fc-list, fc-match, xdg-open). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/cstr.sats"
staload "os/desktop.sats"
staload "os_desktop/desktop_c.sats"
#include "foundation/checked_ix.hats"

(* ---- The first line a program prints ------------------------------------------------------ *)

(* What came of asking a program for a line. *)
datatype LineAsked =
    | LineTold (* the line is there, and the program ended well *)
    | LineThenFailed (* the line is there, but the program ended badly *)
    | LineNone (* it did not start, or printed nothing: the room is as it was *)

(* Runs command and puts the first line it prints into dst, a C string of at most n - 1 bytes. *)
fn first_line{c,n:nat | 1 <= n; n <= c}(
    command: string,
    dst: !BufN(c),
    n: int(n)
):<!wrt> LineAsked = let
    val (held | f) = os_popen(command, "r")
in
    if f > the_null_ptr then let
        prval Some_v(held) = held
        val line = os_fgets(held | bufn_ptr(dst), n, f)
        val status = int_word(os_pclose(held | f))
    in
        if line = the_null_ptr then
            LineNone()
        else if status = 0 then
            LineTold()
        else
            LineThenFailed()
    end else let
        prval None_v() = held
    in
        LineNone()
    end
end

(* Where the file name in a line of fc-list ends ("name: " and what else was asked for): at the first
   colon, the end of the line or the end of the string, whichever is first within the n bytes. *)
fun name_end{c,n,i:nat | i < n; n <= c; c <= SZ_MAX} .<n-i>. (
    line: !BufN(c),
    n: int(n),
    i: int(i)
):<> natLt(n) = let
    val byte = bufn_get(line, i)
in
    if byte = 58 then
        i
    else if byte = 10 then
        i
    else if byte = 0 then
        i
    else if i + 1 < n then
        name_end(line, n, i + 1)
    else
        i
end

(* ---- Fonts -------------------------------------------------------------------------------- *)

(* The file of the first font the command lists, into dst; false when it lists none. *)
fn listed_font{c,n:nat | 1 <= n; n <= c}(
    command: string,
    dst: !BufN(c),
    n: int(n)
):<!wrt> bool = let
    fn named(dst: !BufN(c), n: int(n)):<!wrt> bool = let
        val room = bufn_capacity(dst)
        val stop = name_end(dst, min(n, room), 0)
        val () = bufn_set(dst, stop, 0)
    in
        stop > 0
    end
in
    case+ first_line(command, dst, n) of
    | LineTold() => named(dst, n)
    | LineThenFailed() => named(dst, n)
    | LineNone() => false
end

implement mono_font_file(dst, n) =
    if n < 2 then
        false
    else if listed_font("fc-list \"DejaVu Sans Mono:style=Book\" file 2>/dev/null", dst, n) then
        true
    else if listed_font("fc-list \"Ubuntu Mono:style=Regular\" file 2>/dev/null", dst, n) then
        true
    else if listed_font("fc-list :mono file 2>/dev/null", dst, n) then
        true
    else let
        val () = bufn_set(dst, 0, 0)
    in
        false
    end

(* fc-match answers a name whether or not it has the letters: the file it names has to be there. *)
implement arabic_font_file(dst, n) =
    if n < 2 then
        false
    else let
        val () = bufn_set(dst, 0, 0)
    in
        case+ first_line("fc-match ':lang=ar' -f '%{file}' 2>/dev/null", dst, n) of
        | LineTold() =>
            if bufn_get(dst, 0) = 0 then
                false
            else
                int_word(os_access_at(bufn_ptr(dst), F_OK)) = 0
        | LineThenFailed() => let
                val () = bufn_set(dst, 0, 0)
            in
                false
            end
        | LineNone() => false
    end

(* ---- Links -------------------------------------------------------------------------------- *)

(* The browser is a process of its own: this one starts a process that starts it and ends, so nobody has
   to wait for the browser, and the system collects it when it ends.

   What runs between a fork and the end of the new process (quiet_streams, become_browser, start_browser)
   may only make calls that are safe there: other threads of the program may have held the lock of the
   allocator, of a stream or of the log at the fork. It makes the calls of desktop_c.sats and no other: no
   memory is taken (every value is a word), nothing is logged. *)

(* The three streams of a program lead nowhere, when there is such a place. *)
fn quiet_streams():<!wrt> void = let
    val fd = os_open_file("/dev/null", O_RDWR)
in
    if int_word(fd) >= 0 then let
        (* a stream that could not be led away stays what it was *)
        val _ = os_dup2(fd, STDIN_FILENO)
        (* the same *)
        val _ = os_dup2(fd, STDOUT_FILENO)
        (* the same *)
        val _ = os_dup2(fd, STDERR_FILENO)
        (* nothing was written to it *)
        val _ = os_close(fd)
    in
    end else
        ()
end

(* The url is a word of the command line: no shell reads it. *)
fn become_browser(url: string):<!wrt> void = let
    val () = quiet_streams()
    (* it answers only when there is no xdg-open: the process ends either way *)
    val _ = os_execlp("xdg-open", "xdg-open", url, the_null_ptr)
in
    os_exit_now(127)
end

fn start_browser(url: string):<!wrt> void = let
    val () =
        if int_word(os_fork()) = 0 then
            become_browser(url)
        else
            ()
in
    os_exit_now(0)
end

implement open_link(url) =
    if cstr_is_empty(url) then
        ()
    else let
        val pid = int_word(os_fork())
    in
        if pid = 0 then
            start_browser(url)
        else if pid > 0 then let
            (* it ends at once, and how says nothing about the browser *)
            val _ = os_waitpid(pid, the_null_ptr, 0)
        in
        end else
            ()
    end

(* ---- The folder of the notes ---- *)

(* A program reaches every folder of its user, and none is its own. *)
implement own_notes_folder() = stropt_none()

implement has_folder_dialog() = false

implement folder_ask(folder) = ()

implement folder_is_refused(folder) = false
