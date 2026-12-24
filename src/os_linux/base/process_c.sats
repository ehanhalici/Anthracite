%{#
#include "os_linux/base/process.cats"
%}

fun os_rss_kb():<!ref> int = "mac#anth_rss_kb"
fun os_argc():<!ref> int = "mac#anth_argc"
fun os_argv(i: int):<!ref> string = "mac#anth_argv"
