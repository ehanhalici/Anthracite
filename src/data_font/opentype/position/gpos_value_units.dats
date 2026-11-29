#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_value_work.sats"

(* raw is a uint16 word: 32768..65535 wrap to negative. *)
implement ot_value_signed16(raw) = if raw >= 32768 then raw - 65536 else raw

(* A value record is bounded by ot_value_parse before its fields are read; a field outside the span
   (never a validated record) is logged and contributes 0. *)
fun unreadable(): int = let
    val () = println!("event=gpos_value status=rejected reason=field_outside_span")
in
    0
end

(* A format that omits the field (offset below 0) contributes no font units: the value record has no such member. *)
fun omitted(): int = 0

fun units{n,o,l:nat | o + l <= n}(b: !BufN(n), s: OtSpanAt(o, l), at: int, field: int): int =
    if ilt(field, 0) then
        omitted()
    else let
        val w = ot_u16_row(b, s, iadd(at, field))
    in
        if w.ok then
            ot_value_signed16(w.value)
        else
            unreadable()
    end

implement ot_value_units_n(b, s, at, f) =
    @{
        xPlace = units(b, s, at, f.xp),
        yPlace = units(b, s, at, f.yp),
        xAdvance = units(b, s, at, f.xa),
        yAdvance = units(b, s, at, f.ya)
    }

implement ot_value_device_offset_n(b, s, at, field) =
    if ilt(field, 0) then
        @{ok = true, value = 0}
    else
        ot_u16_row(b, s, iadd(at, field))
