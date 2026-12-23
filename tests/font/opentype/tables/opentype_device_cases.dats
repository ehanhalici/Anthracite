#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_device.sats"
staload "data_font/opentype/tables/opentype_packing.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/tables/opentype_contracts.sats"

fn ot_device_read(b: !Buf, device: OtDeviceInfo, ppem: int): OtDevicePixels = let
    val () = buf_index_borrow(b)
    val r = ot_device_pixels_at(b, device, airlock_int(ppem))
    val () = buf_unindex_borrow(b)
in
    r
end

(* An entry the image does not hold reads as a value no field has. *)
fn ot_device_pixels(b: !Buf, device: OtDeviceInfo, ppem: int): int = let
    val r = ot_device_read(b, device, ppem)
in
    if r.held then r.pixels else 1000
end

(* The same table over an image that ends before its words: a size it covers is not held, a size
   outside its range still adds nothing. *)
fn cut_short(device: OtDeviceInfo): Nat = let
    val short = buf_make(8)
    val inside = ot_device_read(short, device, device.first)
    val outside = ot_device_read(short, device, device.last + 1)
    val () = buf_free(short)
in
    test_miss(not(inside.held)) + test_miss(outside.held andalso ieq(outside.pixels, 0))
end

(* Independent unsigned bit-operation oracle for the division-based kernel. *)
fun expected(packing: OtPacking, word: int, index: int): int = let
    val read_bits: int =
        case+ packing of
        | OtBits2() => 2
        | OtBits4() => 4
        | OtBits8() => 8
    val base: int =
        case+ packing of
        | OtBits2() => 4
        | OtBits4() => 16
        | OtBits8() => 256
    val shift = g0int_sub(16, g0int_mul(g0int_add(index, 1), read_bits))
    val shift_n = airlock_int(shift)
in
    if shift_n >= 0 then let
        val raw = g0uint_lsr(g0int2uint_int_uint(word), shift_n)
        val value = g0uint2int_uint_int(g0uint_land(raw, g0int2uint_int_uint(g0int_sub(base, 1))))
    in
        if ilt(value, g0int_div(base, 2)) then
            value
        else
            g0int_sub(value, base)
    end else let
        val () = println!("event=test_oracle status=rejected reason=negative_shift")
    in
        anth_die_int()
    end
end

fun positions{n:nat} .<n>. (
    n: int(n),
    b: !Buf,
    d: OtDeviceInfo,
    word: int,
    index: int,
    errors: Nat
): Nat =
    if n = 0 then
        errors
    else let
        val want = expected(d.packing, word, index)
        val got = ot_device_pixels(b, d, (d.first + index))
    in
        positions(n - 1, b, d, word, (index + 1), (errors + test_miss(ieq(got, want))))
    end

fun words{n:nat} .<n>. (n: int(n), b: !Buf, d: OtDeviceInfo, word: int, errors: Nat): Nat =
    if n = 0 then
        errors
    else let
        val () = ot_fixture_put16(b, 6, word)
        val count = ((d.last - d.first) + 1)
        val pos_n = airlock_int(count)
        val next = (
            if pos_n >= 0 then
                positions(pos_n, b, d, word, 0, errors)
            else
                errors + 1
        ): Nat
    in
        words(n - 1, b, d, (word + 1), next)
    end

fun parsed(b: !Buf): Nat =
    case+ ot_device_parse(b, ot_fixture_span(b)) of
    | ~DeviceRejected(e) => 1
    | ~DeviceVariation(a, b) => 1
    | ~DeviceAccepted(d) => let
            val errors: Nat = words(WORD16_MODULUS, b, d, 0, 0)
            val outside = ot_device_pixels(b, d, d.first - 1) + ot_device_pixels(b, d, (d.last + 1))
        in
            (errors + test_miss(ieq(outside, 0)) + cut_short(d))
        end

fun check(s: string): Nat = let
    val baseline = mem_live()
    val b = ot_fixture_words(s)
    val errors: Nat = parsed(b)
    val () = buf_free(b)
in
    (errors + test_miss(ieq(mem_live(), baseline)))
end

fun variation(): Nat = let
    val b = ot_fixture_words("FFFF FFFE 8000")
    val errors: Nat =
        case+ ot_device_parse(b, ot_fixture_span(b)) of
        | ~DeviceAccepted(d) => 1
        | ~DeviceRejected(e) => 1
        | ~DeviceVariation(outer, inner) =>
            if ieq(outer, WORD16_MAX_VALUE) andalso ieq(inner, 65534) then
                0
            else
                1
    val () = buf_free(b)
in
    errors
end

implement ot_test_devices() =
    check("000A 0011 0001 0000")
        + check("000A 000D 0002 0000")
        + check("000A 000B 0003 0000")
        + variation()
