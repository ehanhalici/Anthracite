(* Source position of the C translation unit that expands the macro. *)
macdef SOURCE_FILE = $extval(string, "__FILE__")
macdef SOURCE_LINE = $extval(Int, "__LINE__")

(* One line to the log (the error stream), and to the ring of the last ones. *)
fun diag_log_raw{l:int}(
    lvl: string,
    file: string,
    line: int(l),
    tag: string,
    msg: string,
    det: string
):<!wrt> void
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
