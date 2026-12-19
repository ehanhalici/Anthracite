%{#
#include "os/fs.cats"
%}

staload "foundation/arith.sats"

(* Pure C helpers on strings and numbers: no file system, no process state, no
   outside input. Split from os/fs.sats so the M005 wall (tools/lint/ats_modules.py)
   counts only real outside-world faces. *)
(* The untyped length, left only for data_font/opentype/layout/ot_layout_tags.dats; goes with it. *)
fun c_strlen(s: string):<> int = "mac#strlen"
(* strlen as the size_t C gives (unsigned, so never below 0); no bound on it is trusted. *)
fun c_strlen_size(s: string):<> [n:nat] size_t(n) = "mac#strlen"

(* The byte length of a C string as a size: strlen is compared with SZ_MAX as the size_t it is
   before it becomes an int. A string that long is no string the program holds (a Buf is at
   most SZ_MAX bytes, the rest are constants and short outside values), so the refusal is not
   reached; it reads fits = false with length 0, and the caller takes its own refusal path. *)
typedef StrlenFit = @{
    fits = bool,
    length = Sz
}

macdef strlen_fit(s) = let
    val n = c_strlen_size(,(s))
in
    (
        if n <= i2sz(SZ_MAX_VALUE) then
            @{fits = true, length = sz2i(n)}
        else
            @{fits = false, length = 0}
    ): StrlenFit
end

(* The length of a string that fits, 0 for one that does not: for callers whose refusal is
   the empty string. *)
macdef strlen_sz(s) = (strlen_fit(,(s))).length

fun c_strcmp(a: string, b: string):<> int = "mac#strcmp"
fun c_str_byte(s: string, i: int):<> int = "mac#anth_str_byte"
fun c_str_ptr(s: string):<> ptr = "mac#anth_str_ptr"
fun n_i2d(i: int):<> double = "mac#anth_i2d"
fun n_d2i(d: double):<> int = "mac#anth_d2i"
fun n_floor(x: double):<> double = "mac#floor"
