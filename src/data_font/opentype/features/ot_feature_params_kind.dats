#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "data_font/opentype/features/ot_feature_params_kind.sats"

(* Big-endian packed tags: 'size' = 0x73697A65, 'ss' prefix = 0x7373,
   'cv' prefix = 0x6376. Digits are ASCII 48..57. The tag code is a plain int of the layout
   face, so it is read as an unsigned word with shifts, masks and comparisons only: a byte is a
   shift and a mask, a two-digit number is judged from its digits (tens, units) with no
   arithmetic. A tag whose code is negative has a high half above 32767, which no prefix equals. *)
fn size_code():<> uint = 1936292453u

fn stylistic_prefix():<> uint = 29555u

fn variant_prefix():<> uint = 25462u

fn byte_at(code: uint, shift: intGte(0)):<> uint = (code >> shift) land 255u

fn is_digit(v: uint):<> bool = v >= 48u andalso v <= 57u

fn digits_valid(code: uint):<> bool = is_digit(byte_at(code, 8)) andalso is_digit(byte_at(code, 0))

(* ss01-ss20: the tens digit 0 needs units 1-9, 1 takes any units, 2 takes only 0. *)
fn stylistic_number(tens: uint, units: uint):<> bool =
    if tens = 48u then
        units != 48u
    else if tens = 49u then
        true
    else
        tens = 50u andalso units = 48u

(* cv01-cv99: every two-digit number except 00. *)
fn variant_number(tens: uint, units: uint):<> bool = tens != 48u orelse units != 48u

(* The prefix half and both digits of the code. *)
fn two_digits(code: uint, leading: uint):<> bool = (code >> 16) = leading andalso digits_valid(code)

fn stylistic(code: uint):<> bool =
    two_digits(code, stylistic_prefix())
        andalso stylistic_number(byte_at(code, 8), byte_at(code, 0))

fn variant(code: uint):<> bool =
    two_digits(code, variant_prefix()) andalso variant_number(byte_at(code, 8), byte_at(code, 0))

implement ot_params_kind_of(tag) = let
    val c = g0int2uint_int_uint(tag.code)
in
    if c = size_code() then
        ParamsKindSize()
    else if stylistic(c) then
        ParamsKindStylistic()
    else if variant(c) then
        ParamsKindVariant()
    else
        ParamsKindOpaque()
end
