%{#
#include "os/cstr.cats"
%}

staload "foundation/arith.sats"
staload "mem.sats"

(* Pure C helpers on strings and numbers: no file system, no process state, no
   outside input. Apart from the os faces so the M005 wall (tools/lint/ats_modules.py)
   counts only real outside-world faces. *)
(* strlen as the size_t C gives (unsigned, so never below 0); no bound on it is trusted. *)
fun c_strlen_size(s: string):<> [n:nat] size_t(n) = "mac#strlen"

(* The byte length of a C string as a size, or StrlenTooLong for a string too long to be one:
   strlen is compared with SZ_MAX as the size_t it is before it becomes an int. The length lives
   only inside StrlenFits, so a caller cannot take the refusal for a length: it matches both
   constructors (no catch-all) and writes its own refusal in the StrlenTooLong arm. The result is
   boxed: every call allocates one heap cell, freed by the ~ pattern, so a hot path measures once
   and keeps the size. A string that long is no string the program holds (a Buf is at most SZ_MAX
   bytes, the rest are constants and short outside values), so the StrlenTooLong arm is not
   reached. A caller that only asks whether the string is empty uses cstr_is_empty and measures
   nothing. *)
datavtype StrlenResult =
    | StrlenFits of Sz
    | StrlenTooLong of ()

macdef strlen_of(s) = let
    val n = c_strlen_size(,(s))
in
    (
        if n <= i2sz(SZ_MAX_VALUE) then
            StrlenFits(sz2i(n))
        else
            StrlenTooLong()
    ): StrlenResult
end

fun c_strcmp(a: string, b: string):<> int = "mac#strcmp"
fun c_str_byte(s: string, i: int):<> int = "mac#anth_str_byte"
fun c_str_ptr(s: string):<> ptr = "mac#anth_str_ptr"

(* Whether two C strings hold the same bytes. Only the sign of strcmp means anything, so its
   int is read here and becomes the answer; no caller holds the number. *)
macdef cstr_same(a, b) = (c_strcmp(,(a), ,(b)) = 0)

(* The byte of a C string at i, 0 at its NUL and past it. The C function returns the character as
   an unsigned char widened to int (no range is trusted in its type), so taking it as the byte it
   is changes no value and gives the range 0..255 to the caller. *)
macdef cstr_byte(s, i) = byte_nat(byte_of_int(c_str_byte(,(s), ,(i))))

(* The byte of s at i, an index its type places before the NUL: one load. c_str_byte looks for the
   NUL from the start at every call, so it is for a first few bytes; a walk along a string holds it
   as the string(n) it is (airlock_string) and reads it here. *)
macdef str_byte(s, i) = byte_nat(byte_of_int(char2u2int0(string_get_at_gint(,(s), ,(i)))))

(* Whether a C string is empty: its first byte is the NUL. No length is measured, so a caller
   that only asks this has no too-long case. *)
macdef cstr_is_empty(s) = (cstr_byte(,(s), 0) = 0)

fun n_i2d(i: int):<> double = "mac#anth_i2d"
fun n_d2i(d: double):<> int = "mac#anth_d2i"
fun n_floor(x: double):<> double = "mac#floor"
