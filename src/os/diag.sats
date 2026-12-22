%{#
#include "os/diag.cats"
%}

(* Source position of the C translation unit that expands the macro. *)
macdef SOURCE_FILE = $extval(string, "__FILE__")
macdef SOURCE_LINE = $extval(int, "__LINE__")

fun diag_log_raw(
    lvl: string,
    file: string,
    line: int,
    tag: string,
    msg: string,
    det: string
):<!wrt> void = "mac#anth_diag_log"
fun report_failure(event: string, path: string):<!wrt> void

(* A line told from the source position the caller names (its own, with the two macros above): the
   position goes to the C logger as it is, through no function. *)
macdef log_error_at(file, line, tag, msg, det) =
    diag_log_raw("ERROR", ,(file), ,(line), ,(tag), ,(msg), ,(det))
macdef log_warn_at(file, line, tag, msg, det) =
    diag_log_raw("WARN", ,(file), ,(line), ,(tag), ,(msg), ,(det))
macdef log_info_at(file, line, tag, msg, det) =
    diag_log_raw("INFO", ,(file), ,(line), ,(tag), ,(msg), ,(det))

fun log_error(tag: string, msg: string, det: string):<!wrt> void
fun log_warn(tag: string, msg: string, det: string):<!wrt> void
fun log_info(tag: string, msg: string, det: string):<!wrt> void
fun log_debug(tag: string, msg: string, det: string):<!wrt> void
