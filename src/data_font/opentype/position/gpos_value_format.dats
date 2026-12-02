#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_value_work.sats"

(* One bit of the format code: a set bit puts its field at the running offset and moves the offset
   on by the two bytes of the word. The offset never falls and never grows by more than 2. *)
typedef FormatStep(t:int) = [t2,o:int |
    t <= t2;
    t2 <= t + 2;
    o >= ~1;
    o <= t;
    o == ~1 || o + 2 <= t2
] @{
    next = int(t2),
    at = int(o)
}

fun step{b,t:nat | b < 2; t <= 14}(bit: int(b), t: int(t)): FormatStep(t) =
    if bit = 0 then
        @{next = t, at = ~1}
    else
        @{next = t + 2, at = t}

(* The eight bits of a byte code, low to high: xp yp xa ya xd yd xad yad. The size is the running
   offset after the last bit, so every field lies inside the record by construction. *)
implement ot_value_format_of(code) = let
    val c1 = code / 2
    val c2 = c1 / 2
    val c3 = c2 / 2
    val c4 = c3 / 2
    val c5 = c4 / 2
    val c6 = c5 / 2
    val c7 = c6 / 2
    val s0 = step(code % 2, 0)
    val s1 = step(c1 % 2, s0.next)
    val s2 = step(c2 % 2, s1.next)
    val s3 = step(c3 % 2, s2.next)
    val s4 = step(c4 % 2, s3.next)
    val s5 = step(c5 % 2, s4.next)
    val s6 = step(c6 % 2, s5.next)
    val s7 = step(c7 % 2, s6.next)
in
    @{
        size = s7.next,
        xp = s0.at,
        yp = s1.at,
        xa = s2.at,
        ya = s3.at,
        xd = s4.at,
        yd = s5.at,
        xad = s6.at,
        yad = s7.at
    }
end

(* A word of a typed reader: a byte is a format, anything else is rejected. *)
implement ot_value_format_word(code) =
    if code <= 255 then
        ValueFormatAccepted(ot_value_format_of(code))
    else
        ValueFormatRejected()

(* The caller's code is any int: a byte is a format, anything else is rejected (the test-only
   face's one gate: the lift is airlock_int, the comparisons are the face's own). Only the
   conformance tests call it. *)
implement ot_value_format(code0) = let
    val code = airlock_int(code0)
in
    if code < 0 then
        ValueFormatRejected()
    else if code > 255 then
        ValueFormatRejected()
    else
        ValueFormatAccepted(ot_value_format_of(code))
end

implement ot_value_field(f, field) =
    case+ field of
    | ValueXPlace() => f.xp
    | ValueYPlace() => f.yp
    | ValueXAdvance() => f.xa
    | ValueYAdvance() => f.ya
    | ValueXPlaceDevice() => f.xd
    | ValueYPlaceDevice() => f.yd
    | ValueXAdvanceDevice() => f.xad
    | ValueYAdvanceDevice() => f.yad
