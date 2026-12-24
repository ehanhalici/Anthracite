(* The runner of tests/os/verify_log.py: tells the log line of argv, argv[1] times over: the level, the
   file, the line number, the tag, the message and the detail. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/diag.sats"
staload "support/test_os_airlock.sats"
#include "foundation/checked_ix.hats"

fun tell{n:nat} .<n>. (
    left: int(n),
    level: string,
    file: string,
    line: Int,
    tag: string,
    message: string,
    detail: string
): void =
    if left > 0 then let
        val () = diag_log_raw(level, file, line, tag, message, detail)
    in
        tell(left - 1, level, file, line, tag, message, detail)
    end else
        ()

implement main(argc, argv) =
    if argc = 8 then let
        val times = int_word(c_atoi(argv[1]))
        val line = int_word(c_atoi(argv[4]))
    in
        if times >= 0 then let
            val () = tell(times, argv[2], argv[3], line, argv[5], argv[6], argv[7])
        in
            0
        end else
            1
    end else
        1
