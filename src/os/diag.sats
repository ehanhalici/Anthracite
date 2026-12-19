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
fun report_failure_at(event: string, path: string, file: string, line: int):<!wrt> void

fun log_error_at(file: string, line: int, tag: string, msg: string, det: string):<!wrt> void
fun log_warn_at(file: string, line: int, tag: string, msg: string, det: string):<!wrt> void
fun log_info_at(file: string, line: int, tag: string, msg: string, det: string):<!wrt> void

fun log_error(tag: string, msg: string, det: string):<!wrt> void
fun log_warn(tag: string, msg: string, det: string):<!wrt> void
fun log_info(tag: string, msg: string, det: string):<!wrt> void
fun log_debug(tag: string, msg: string, det: string):<!wrt> void
