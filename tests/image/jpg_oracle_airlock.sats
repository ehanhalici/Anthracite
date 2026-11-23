(* stb_image test oracle (tests/image/jpg_oracle_c.cats). Test-only boundary. *)

%{#
#include "image/jpg_oracle_c.cats"
%}

fun oracle_c_decode(buf: ptr, len: int, w: &int >> _, h: &int >> _): ptr = "mac#oracle_c_decode"
fun oracle_c_free(p: ptr): void = "mac#oracle_c_free"
fun oracle_c_is_null(p: ptr): int = "mac#oracle_c_is_null"
fun oracle_c_byte_at(p: ptr, i: int): int = "mac#oracle_c_byte_at"
fun oracle_c_print_result(name: string, ok: int): void = "mac#oracle_c_print_result"
fun oracle_c_print_fixture(path: string, errors: Nat): void = "mac#oracle_c_print_fixture"
