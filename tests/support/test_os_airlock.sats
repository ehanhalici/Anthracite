(* libc entry points used by test drivers only (never linked into the app). *)

%{#
#include <stdlib.h>
%}

fun c_atoi(s: string): int = "mac#atoi"
