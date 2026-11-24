%{#
#include "os/fs.cats"
%}

(* Pure C helpers on strings and numbers: no file system, no process state, no
   outside input. Split from os/fs.sats so the M005 wall (tools/lint/ats_modules.py)
   counts only real outside-world faces. *)
fun c_strlen(s: string): int = "mac#strlen"
fun c_strcmp(a: string, b: string): int = "mac#strcmp"
fun c_str_byte(s: string, i: int): int = "mac#anth_str_byte"
fun c_str_ptr(s: string): ptr = "mac#anth_str_ptr"
fun n_i2d(i: int): double = "mac#anth_i2d"
fun n_d2i(d: double): int = "mac#anth_d2i"
fun n_cos(x: double): double = "mac#cos"
fun n_floor(x: double): double = "mac#floor"
