(* The environment of a test program, on Windows. The C library's own call takes an empty value for none. *)

%{#
#include <windows.h>
%}

fun environment_put(name: string, value: string): int = "mac#SetEnvironmentVariableA"

macdef set_env(name, value, overwrite) = environment_put(,(name), ,(value))
