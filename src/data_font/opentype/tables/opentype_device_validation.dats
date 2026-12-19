#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_device.sats"
staload "data_font/opentype/tables/opentype_packing.sats"

(* The last word of the packed values is proven inside the span (6 + 2*words <= length): the bits
   after the last value are zero. *)
fn padding_valid{n,o,l,v,w:nat | o + l <= n; o + l <= SZ_MAX; 1 <= w; 6 + 2 * w <= l; v <= 65536}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    packing: OtPacking,
    values: int(v),
    words: int(w)
):<1> bool = let
    val unused = ot_packing_unused(packing, values)
    val last = ot_u16_at(b, s, 6 + 2 * (words - 1))
in
    last % ot_power2(unused) = 0
end

(* The packed words that hold last - first + 1 values lie inside the span. *)
fn packed_values{n,o,l,f,e:nat | o + l <= n; o + l <= SZ_MAX; 6 <= l; f <= e; e <= 65535}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    packing: OtPacking,
    first: int(f),
    last: int(e)
):<1> OtDeviceRead = let
    val values = last - first + 1
    val words = ot_packing_words(packing, values)
in
    if 6 + 2 * words > s.length then
        DeviceRejected(ot_error(OtBounds(), s))
    else if not(padding_valid(b, s, packing, values, words)) then
        DeviceRejected(ot_error(OtPadding(), s))
    else
        DeviceAccepted(@{span = s, packing = packing, first = first, last = last})
end

fn packed{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 6 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    packing: OtPacking
):<1> OtDeviceRead = let
    val first = ot_u16_at(b, s, 0)
    val last = ot_u16_at(b, s, 2)
in
    if last < first then
        DeviceRejected(ot_error(OtBounds(), s))
    else
        packed_values(b, s, packing, first, last)
end

fn parse_encoding{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
):<1> OtDeviceRead =
    if s.length < 6 then
        DeviceRejected(ot_error(OtBounds(), s))
    else let
        val code = ot_u16_at(b, s, 4)
    in
        if code = WORD16_SIGN_BIT then
            DeviceVariation(ot_u16_at(b, s, 0), ot_u16_at(b, s, 2))
        else
            case+ ot_packing_of(code) of
            | ~None_vt() => DeviceRejected(ot_error(OtFormat(), s))
            | ~Some_vt(packing) => packed(b, s, packing)
    end

(* The one gate of a device table: the span inside the image, and so the first SZ_MAX bytes. *)
implement ot_device_parse_n(b, s) = let
    val cap = bufn_capacity(b)
in
    parse_encoding(b, s)
end

fn parse_bound{n:nat}(b: !BufN(n), s0: OtSpan):<1> OtDeviceRead = let
    val s = ot_span_lift(s0)
    val m = bufn_len(b)
in
    if ot_span_in(m, s) then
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
