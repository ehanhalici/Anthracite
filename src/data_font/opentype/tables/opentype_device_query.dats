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

(* An entry outside the image or the span: a parsed table always holds it. *)
fn absent():<> OtDevicePixels = @{held = false, pixels = 0}

(* The field of the entry at an index of the table, in the word its slot names. *)
fn field_at{n,o,l,i:nat | o + l <= n; o + l <= SZ_MAX; i <= 65535}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    packing: OtPacking,
    index: int(i)
):<1> OtDevicePixels = let
    val slot = ot_packing_slot(packing, index)
    val k = slot.word
    and after = slot.after
in
    if 6 + 2 * k + 2 > s.length then
        absent()
    else let
        val pixels = ot_packing_field(packing, ot_u16_at(b, s, 6 + 2 * k), after)
    in
        @{held = true, pixels = pixels}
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
):<1> OtDevicePixels = field_at(b, s, packing, ppem - first)

(* A ppem inside the stored size range [first, last] of uint16 sizes: the descriptor's span is
   bound to the image once, the entry then read with no further test. *)
implement ot_device_pixels_at(b, d, ppem) = let
    val first = d.first
in
    if ppem < first then
        @{held = true, pixels = 0}
    else if ppem > d.last then
        @{held = true, pixels = 0}
    else let
        val s = ot_span_lift(d.span)
        val m = bufn_len(b)
    in
        if ot_span_in(m, s) then
            entry_at(b, s, d.packing, first, ppem)
        else
            absent()
    end
end
