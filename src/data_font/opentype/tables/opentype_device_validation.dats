#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_device.sats"
staload "data_font/opentype/tables/opentype_packing.sats"

(* The last word of the packed values is proven inside the span (6 + 2*words <= length). *)
fun padding_valid{n,o,l,w:nat | o + l <= n; 1 <= w; 6 + 2 * w <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    values: int,
    read_bits: int,
    words: int(w)
): bool = let
    val unused = ot_mod16(isub(16, ot_mod16(imul(values, read_bits))))
    val last = ot_u16n(b, s, 6 + 2 * (words - 1))
in
    ieq(imod(last, ot_power2(unused)), 0)
end

fun packed{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    packing: OtPacking
): OtDeviceRead =
    if s.length < 6 then
        DeviceRejected(ot_error(OtBounds(), s))
    else let
        val first = ot_u16n(b, s, 0)
        val last = ot_u16n(b, s, 2)
        val values = iadd(isub(last, first), 1)
        val read_bits = ot_packing_bits(packing)
        val words = airlock_int(idiv(iadd(imul(values, read_bits), 15), 16))
    in
        if last < first then
            DeviceRejected(ot_error(OtBounds(), s))
        else if words < 1 then
            DeviceRejected(ot_error(OtBounds(), s))
        else if 6 + 2 * words > s.length then
            DeviceRejected(ot_error(OtBounds(), s))
        else if not(padding_valid(b, s, values, read_bits, words)) then
            DeviceRejected(ot_error(OtPadding(), s))
        else
            DeviceAccepted(@{span = s, packing = packing, first = first, last = last})
    end

fun parse_encoding{n,o,l:nat | o + l <= n}(b: !BufN(n), s: OtSpanAt(o, l)): OtDeviceRead =
    if s.length < 6 then
        DeviceRejected(ot_error(OtBounds(), s))
    else let
        val code = ot_u16n(b, s, 4)
    in
        if ieq(code, WORD16_SIGN_BIT) then
            DeviceVariation(ot_u16n(b, s, 0), ot_u16n(b, s, 2))
        else
            case+ ot_packing_of(code) of
            | ~None_vt() => DeviceRejected(ot_error(OtFormat(), s))
            | ~Some_vt(packing) => packed(b, s, packing)
    end

implement ot_device_parse_n(b, s) = parse_encoding(b, s)

fun parse_bound{n:nat}(b: !BufN(n), s0: OtSpan): OtDeviceRead = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        ot_device_parse_n(b, s)
    else
        DeviceRejected(ot_error(OtBounds(), s0))
end

implement ot_device_parse(b, s) = let
    val () = buf_index_borrow(b)
    val r = parse_bound(b, s)
    val () = buf_unindex_borrow(b)
in
    r
end
