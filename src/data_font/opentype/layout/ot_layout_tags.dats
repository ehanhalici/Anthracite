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

fn byte_valid(value: Nat):<> bool = value >= 32 andalso value <= 126

(* A tag is four printable ASCII bytes; the top bit of the first byte is clear in a nonnegative word. *)
implement ot_tag_valid(code) =
    if code < 0 then
        false
    else
        byte_valid(code / 16777216)
            andalso byte_valid((code / 65536) % 256)
            andalso byte_valid((code / 256) % 256)
            andalso byte_valid(code % 256)

(* A byte of a C string is an unindexed number (os/cstr.sats, no range is trusted): it is typed
   once, as any 32-bit int, and the printable test (byte_valid's) gives the range; any other byte is
   ~1. *)
fn printable(value: int):<> [v:int | v == ~1 || (32 <= v && v <= 126)] int(v) = let
    val v = int_of_llint(llint_of_any_int(value))
in
    if v < 32 then ~1 else if v > 126 then ~1 else v
end

(* A string too long to be a size (os/cstr.sats) is no tag. *)
fn four_bytes(text: string):<> bool =
    case+ strlen_of(text) of
    | ~StrlenFits(n) => n = 4
    | ~StrlenTooLong() => false

(* The word of four printable bytes: at most 126 * 2^24 + ... < 2^31, a proven sum. *)
implement ot_tag_of_string(text) =
    if not(four_bytes(text)) then
        None_vt()
    else let
        val a = printable(c_str_byte(text, 0))
        and b = printable(c_str_byte(text, 1))
        val c = printable(c_str_byte(text, 2))
        and d = printable(c_str_byte(text, 3))
    in
        if a < 0 then
            None_vt()
        else if b < 0 then
            None_vt()
        else if c < 0 then
            None_vt()
        else if d < 0 then
            None_vt()
        else
            Some_vt(@{code = ((a * 256 + b) * 256 + c) * 256 + d})
    end

implement ot_tag_code_n(b, s, p) = let
    val cap = bufn_capacity(b)
in
    ot_u32_at(b, s, p)
end

implement ot_tag_at_n(b, s, p) = @{code = ot_tag_code_n(b, s, p)}

implement ot_tag_default() = @{code = 1145457748}
