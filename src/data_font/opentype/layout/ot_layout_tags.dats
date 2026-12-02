#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "os/cstr.sats"
staload "data_font/opentype/layout/ot_layout_tags.sats"

fun byte_valid(value: int): bool = value >= 32 andalso value <= 126

(* A tag is four printable ASCII bytes; the top bit of the first byte is clear in a nonnegative word. *)
implement ot_tag_valid(code) =
    if code < 0 then
        false
    else
        byte_valid(code / 16777216)
            andalso byte_valid((code / 65536) % 256)
            andalso byte_valid((code / 256) % 256)
            andalso byte_valid(code % 256)

(* The bytes of a C string are unindexed numbers (os/cstr.sats): the word of four validated bytes
   is composed on the checked operations of common.hats until the string reader states their range. *)
implement ot_tag_of_string(text) =
    if c_strlen(text) != 4 then
        None_vt()
    else let
        val a = c_str_byte(text, 0)
        and b = c_str_byte(text, 1)
        val c = c_str_byte(text, 2)
        and d = c_str_byte(text, 3)
    in
        if not(byte_valid(a) andalso byte_valid(b) andalso byte_valid(c) andalso byte_valid(d)) then
            None_vt()
        else
            Some_vt(@{code = iadd(imul(iadd(imul(iadd(imul(a, 256), b), 256), c), 256), d)})
    end

implement ot_tag_code_n(b, s, p) = ot_u32n(b, s, p)

implement ot_tag_at_n(b, s, p) = @{code = ot_tag_code_n(b, s, p)}

implement ot_tag_default() = @{code = 1145457748}
