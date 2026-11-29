#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"

(* Binary search over the rows [lo, hi), proven inside the span; a row value is a uint16
   by the reader, so the class needs no range check. *)
fun range_value
    {n,o,l,h,c:nat | o + l <= n; h + 6 * c <= l}
    {lo,hi:nat | lo <= hi; hi <= c}
    .<hi-lo>.
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    head: int(h),
    count: int(c),
    gid: int,
    lo: int(lo),
    hi: int(hi)
): natLte(65535) =
    if lo >= hi then
        0
    else let
        val mid = ot_midpoint(lo, hi)
        val row = ot_range_at_n(b, s, head, mid)
    in
        if ilt(gid, row.first) then
            range_value(b, s, head, count, gid, lo, mid)
        else if igt(gid, row.last) then
            range_value(b, s, head, count, gid, mid + 1, hi)
        else
            row.value
    end

(* A glyph the table does not list (below first or past count) is in class 0, the
   OpenType default class: an answer of the format, not a corrected value. *)
fun unlisted(): natLte(65535) = 0

fun list_value{n,o,l,h,c:nat | o + l <= n; h + 2 * c <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    head: int(h),
    count: int(c),
    index: int
): natLte(65535) = let
    val i = airlock_int(index)
in
    if i >= 0 then (
        if i < count then
            ot_u16n(b, s, head + 2 * i)
        else
            unlisted()
    ) else
        unlisted()
end

(* The descriptor is bound to the image once: its span inside the bytes and its rows inside
   its span. A validated table of this image always binds; one that does not is logged and
   answered as class 0, never a read outside its rows. *)
fun unbound(): natLte(65535) = let
    val () = println!("event=classdef status=rejected reason=descriptor_outside_image")
in
    0
end

fun value_of{n:nat}(b: !BufN(n), c: OtClassInfo, gid: int): natLte(65535) = let
    val s = ot_span_lift(c.span)
    val k = airlock_int(c.count)
in
    if not(ot_span_in(bufn_len(b), s)) then
        unbound()
    else if k < 0 then
        unbound()
    else
        case+ c.encoding of
        | OtList() =>
            if 6 + 2 * k <= s.length then
                list_value(b, s, 6, k, isub(gid, c.first))
            else
                unbound()
        | OtRanges() =>
            if 4 + 6 * k <= s.length then
                range_value(b, s, 4, k, gid, 0, k)
            else
                unbound()
end

implement ot_classdef_value_n(b, c, gid) = value_of(b, c, gid)

(* A bound definition: the span and rows were proven inside the image when it was bound. *)
implement ot_classdef_bind{m}(m, c) = let
    val s = ot_span_lift(c.span)
    val k = airlock_int(c.count)
in
    if not(ot_span_in(m, s)) then
        None_vt()
    else if k < 0 then
        None_vt()
    else if s.length = 0 then (
        if k = 0 then
            Some_vt(ot_classdef_vacant(m))
        else
            None_vt()
    ) else
        case+ c.encoding of
        | OtList() =>
            if 6 + 2 * k <= s.length then
                Some_vt(@{
                    image = m,
                    span = s,
                    head = 6,
                    encoding = OtList(),
                    list = k,
                    ranges = 0,
                    first = c.first,
                    maximum = c.maximum
                })
            else
                None_vt()
        | OtRanges() =>
            if 4 + 6 * k <= s.length then
                Some_vt(@{
                    image = m,
                    span = s,
                    head = 4,
                    encoding = OtRanges(),
                    list = 0,
                    ranges = k,
                    first = c.first,
                    maximum = c.maximum
                })
            else
                None_vt()
end

implement ot_classdef_vacant{m}(image) =
    @{
        image = image,
        span = @{offset = 0, length = 0},
        head = 0,
        encoding = OtList(),
        list = 0,
        ranges = 0,
        first = 0,
        maximum = 0
    }

implement ot_classdef_value_bound{n,m}(b, c, gid) =
    case+ c.encoding of
    | OtList() =>
        if c.list > 0 then
            list_value(b, c.span, 6, c.list, isub(gid, c.first))
        else
            unlisted()
    | OtRanges() =>
        if c.ranges > 0 then
            range_value(b, c.span, 4, c.ranges, gid, 0, c.ranges)
        else
            unlisted()
