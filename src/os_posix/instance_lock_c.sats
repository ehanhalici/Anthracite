%{#
#include "os_posix/instance_lock.cats"
%}

fun os_instance_lock(path: string, owner_pid: &int >> _):<!wrt> int = "mac#anth_instance_lock"
fun os_instance_unlock(fd: int):<!wrt> void = "mac#anth_instance_unlock"
