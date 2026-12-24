%{#
#include "os_posix/stop_signal.cats"
%}

fun os_stop_signal_watch():<!wrt> void = "mac#anth_install_signals"
fun os_stop_signal_came():<!ref> int = "mac#anth_sig_received"
