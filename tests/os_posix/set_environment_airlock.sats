(* The environment of a test program, on a POSIX system. *)

%{#
#include <stdlib.h>
%}

fun set_env(name: string, value: string, overwrite: int): int = "mac#setenv"
