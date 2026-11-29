#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/checked_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_device.sats"
staload "data_font/opentype/tables/opentype_packing.sats"

(* The stored descriptor is bound to the image once per query: its span inside the bytes and
   the word of the entry inside its span. A validated device always binds; one that does not is
   logged and adjusts by 0, never reads outside its words. *)
fun unbound(): int = let
    val () = println!("event=device status=rejected reason=descriptor_outside_image")
in
    0
end

fun delta_at{n:nat}(b: !BufN(n), d: OtDeviceInfo, index: int): int = let
    val read_bits = ot_packing_bits(d.packing)
    val per_word = idiv(16, read_bits)
    val s = ot_span_lift(d.span)
    val k = airlock_int(idiv(index, per_word))
in
    if not(ot_span_in(bufn_len(b), s)) then
        unbound()
    else if k < 0 then
        unbound()
    else if 6 + 2 * k + 2 > s.length then
        unbound()
    else let
        val word = ot_u16n(b, s, 6 + 2 * k)
        val shift = ot_mod16(isub(16, imul(iadd(imod(index, per_word), 1), read_bits)))
        val base = ot_packing_base(d.packing)
        val raw = imod(idiv(word, ot_power2(shift)), base)
    in
        if ige(raw, idiv(base, 2)) then
            isub(raw, base)
        else
            raw
    end
end

implement ot_device_pixels_n(b, d, ppem) =
    if ilt(ppem, d.first) orelse igt(ppem, d.last) then
        0
    else
        checked_between("ot_device_pixels", delta_at(b, d, isub(ppem, d.first)), ~128, 127)

implement ot_device_pixels(b, d, ppem) = let
    val () = buf_index_borrow(b)
    val r = ot_device_pixels_n(b, d, ppem)
    val () = buf_unindex_borrow(b)
in
    r
end
