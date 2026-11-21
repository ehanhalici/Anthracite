(* libc entry points used by test drivers only (never linked into the app). *)

%{#
#include <stdlib.h>
#include <unistd.h>
%}

fun c_atoi(s: string): int = "mac#atoi"
fun set_env(name: string, value: string, overwrite: int): int = "mac#setenv"
fun pause_microseconds(us: int): int = "mac#usleep"
