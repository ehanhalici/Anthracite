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

(* The stored descriptor is bound to the image once per query: its span inside the bytes and
   the word of the entry inside its span. A validated device always binds; one that does not is
   logged and adjusts by 0, never reads outside its words. *)
fn unbound():<1> [d:int | ~128 <= d; d <= 127] int(d) = let
    val () = println!("event=device status=rejected reason=descriptor_outside_image")
in
    0
end

(* The field of the entry at an index of the table, in the word its slot names. *)
fn field_at{n,o,l,i:nat | o + l <= n; o + l <= SZ_MAX; i <= 65535}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    packing: OtPacking,
    index: int(i)
):<1> [d:int | ~128 <= d; d <= 127] int(d) = let
    val slot = ot_packing_slot(packing, index)
    val k = slot.word
    and after = slot.after
in
    if 6 + 2 * k + 2 > s.length then
        unbound()
    else let
        val word = ot_u16_at(b, s, 6 + 2 * k)
    in
        ot_packing_field(packing, word, after)
    end
end

(* A ppem inside the table's size range, from a first size that is a uint16 (a parse never stores
   another): the entry index is ppem - first. *)
fn entry_at{n,o,l,f,p:nat | o + l <= n; o + l <= SZ_MAX; f <= p; p <= 65535}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    packing: OtPacking,
    first: int(f),
    ppem: int(p)
):<1> [d:int | ~128 <= d; d <= 127] int(d) = field_at(b, s, packing, ppem - first)

(* A ppem inside the stored size range [first, last] of uint16 sizes: the descriptor's span is
   bound to the image once, the entry then read with no further test. *)
implement ot_device_pixels_at(b, d, ppem) = let
    val first = d.first
in
    if ppem < first then
        0
    else if ppem > d.last then
        0
    else let
        val s = ot_span_lift(d.span)
        val m = bufn_len(b)
    in
        if ot_span_in(m, s) then
            entry_at(b, s, d.packing, first, ppem)
        else
            unbound()
    end
end

implement ot_device_pixels_n(b, d, ppem) = ot_device_pixels_at(b, d, airlock_int(ppem))

implement ot_device_pixels(b, d, ppem) = let
    val () = buf_index_borrow(b)
    val r = ot_device_pixels_n(b, d, ppem)
    val () = buf_unindex_borrow(b)
in
    r
end
