%{#
#include "os_posix/base/log.cats"
%}

fun os_log(
    lvl: string,
    file: string,
    line: int,
    tag: string,
    msg: string,
    det: string
):<!wrt> void = "mac#anth_diag_log"
