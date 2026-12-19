%{#
#include "os/fs.cats"
%}

staload "foundation/arith.sats"

(* Pure C helpers on strings and numbers: no file system, no process state, no
   outside input. Split from os/fs.sats so the M005 wall (tools/lint/ats_modules.py)
   counts only real outside-world faces. *)
(* strlen as the size_t C gives (unsigned, so never below 0); no bound on it is trusted. *)
fun c_strlen_size(s: string):<> [n:nat] size_t(n) = "mac#strlen"

(* The byte length of a C string as a size, or STRLEN_TOO_LONG (SZ_MAX + 1, one past every size)
   for a string too long to be one: strlen is compared with SZ_MAX as the size_t it is before it
   becomes an int. The result is flat (no heap cell: a boxed sum would allocate on every draw) and
   its type keeps the two cases apart: only after strlen_fits does the value read as a size, so a
   caller cannot take the refusal for a length and writes its own refusal in the else branch. A
   string that long is no string the program holds (a Buf is at most SZ_MAX bytes, the rest are
   constants and short outside values), so the else branch is not reached. A caller that only asks
   whether the string is empty uses cstr_is_empty and measures nothing. *)
stadef STRLEN_TOO_LONG = SZ_MAX + 1

macdef STRLEN_TOO_LONG = 1073741824

typedef StrlenResult = [n:nat | n <= STRLEN_TOO_LONG] int(n)

macdef strlen_of(s) = let
    val n = c_strlen_size(,(s))
in
    (
        if n <= i2sz(SZ_MAX_VALUE) then
            sz2i(n)
        else
            STRLEN_TOO_LONG
    ): StrlenResult
end

(* Whether a strlen_of result is a size (in the then branch the solver has n <= SZ_MAX). *)
macdef strlen_fits(n) = (,(n) <= SZ_MAX_VALUE)

fun c_strcmp(a: string, b: string):<> int = "mac#strcmp"
fun c_str_byte(s: string, i: int):<> int = "mac#anth_str_byte"
fun c_str_ptr(s: string):<> ptr = "mac#anth_str_ptr"

(* Whether a C string is empty: its first byte is the NUL. No length is measured, so a caller
   that only asks this has no too-long case. *)
macdef cstr_is_empty(s) = (c_str_byte(,(s), 0) = 0)

fun n_i2d(i: int):<> double = "mac#anth_i2d"
fun n_d2i(d: double):<> int = "mac#anth_d2i"
fun n_floor(x: double):<> double = "mac#floor"
