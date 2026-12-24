%{#
#include "os_posix/desktop.cats"
%}

fun os_fc_font(dst: ptr, n: int):<!wrt> int = "mac#anth_fc_font"
fun os_fc_arabic_font(dst: ptr, n: int):<!wrt> int = "mac#anth_fc_arabic_font"
fun os_open_url(url: string):<!wrt> void = "mac#anth_open_url"
