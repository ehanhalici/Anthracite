#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"

(* Binary search over the rows [lo, hi), proven inside the span (and the span inside the first
   SZ_MAX bytes); a row value is a uint16 by the reader, so the class needs no range check. *)
fun range_value
    {n,o,l,h,c:nat | o + l <= n; o + l <= SZ_MAX; h + 6 * c <= l}
    {g:int}
    {lo,hi:nat | lo <= hi; hi <= c}
    .<hi-lo>.
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    head: int(h),
    count: int(c),
    gid: int(g),
    lo: int(lo),
    hi: int(hi)
):<1> natLte(65535) =
    if lo >= hi then
        0
    else let
        val mid = ot_midpoint_at(lo, hi)
        val row = ot_range_row_at(b, s, head, mid)
    in
        if gid < row.first then
            range_value(b, s, head, count, gid, lo, mid)
        else if gid > row.last then
            range_value(b, s, head, count, gid, mid + 1, hi)
        else
            row.value
    end

(* A glyph the table does not list (below first or past count) is in class 0, the OpenType
   default class: an answer of the format, not a corrected value. *)
fn unlisted():<> natLte(65535) = 0

fn list_value{n,o,l,h,c,f:nat | o + l <= n; o + l <= SZ_MAX; h + 2 * c <= l; f <= 65535}{g:int}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    head: int(h),
    count: int(c),
    first: int(f),
    gid: int(g)
):<1> natLte(65535) =
    if gid < first then
        unlisted()
    else let
        val index = gid - first
    in
        if index < count then
            ot_u16_at(b, s, head + 2 * index)
        else
            unlisted()
    end

(* A bound definition: the span and rows were proven inside the image when it was bound, and a
   definition with no rows is the empty search or the empty list, so no row is read for it. *)
implement ot_classdef_value_bound_at{n,m}(b, c, gid) =
    case+ c.encoding of
    | OtList() => list_value(b, c.span, c.head, c.list, c.first, gid)
    | OtRanges() => range_value(b, c.span, c.head, c.ranges, gid, 0, c.ranges)

(* The face for callers whose glyph carries no index: it is lifted at this entry. *)
implement ot_classdef_value_bound{n,m}(b, c, glyph) =
    ot_classdef_value_bound_at{n,m}(b, c, airlock_int(glyph))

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

(* The unbound faces take a stored descriptor whose span is plain numbers: the gate lifts it once
   and tests it against the image (the counts are uint16 values by their type). A validated table of this image always passes; one that does not is
   logged and answered as class 0, never a read outside its rows. *)
fn unbound():<1> natLte(65535) = let
    val () = println!("event=classdef status=rejected reason=descriptor_outside_image")
in
    0
end

fn value_rows{n,o,l,k,f:nat | o + l <= n; o + l <= SZ_MAX; k <= 65535; f <= 65535}{g:int}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    encoding: OtEncoding,
    k: int(k),
    first: int(f),
    gid: int(g)
):<1> natLte(65535) =
    case+ encoding of
    | OtList() =>
        if 6 + 2 * k <= s.length then
            list_value(b, s, 6, k, first, gid)
        else
            unbound()
    | OtRanges() =>
        if 4 + 6 * k <= s.length then
            range_value(b, s, 4, k, gid, 0, k)
        else
            unbound()

implement ot_classdef_value_n(b, c, glyph) = let
    val s = ot_span_lift(c.span)
    val m = bufn_len(b)
    val gid = airlock_int(glyph)
in
    if ot_span_in(m, s) then
        value_rows(b, s, c.encoding, c.count, c.first, gid)
    else
        unbound()
end

fun bind_rows
    {m:nat}
    {o,l,k,f,x:nat | o + l <= m; o + l <= SZ_MAX; k <= 65535; f <= 65535; x <= 65535}
(
    image: int(m),
    s: OtSpanAt(o, l),
    encoding: OtEncoding,
    k: int(k),
    first: int(f),
    maximum: int(x)
):<!ntm> Option_vt(OtClassDefBoundOf(m)) =
    case+ encoding of
    | OtList() =>
        if 6 + 2 * k <= s.length then
            Some_vt(@{
                image = image,
                span = s,
                head = 6,
                encoding = OtList(),
                list = k,
                ranges = 0,
                first = first,
                maximum = maximum
            })
        else
            None_vt()
    | OtRanges() =>
        if 4 + 6 * k <= s.length then
            Some_vt(@{
                image = image,
                span = s,
                head = 4,
                encoding = OtRanges(),
                list = 0,
                ranges = k,
                first = first,
                maximum = maximum
            })
        else
            None_vt()

fn bind_in{m:nat}{o,l:nat | o + l <= m; o + l <= SZ_MAX}(
    image: int(m),
    s: OtSpanAt(o, l),
    c: OtClassInfo
):<!ntm> Option_vt(OtClassDefBoundOf(m)) =
    if s.length = 0 then (
        if c.count = 0 then
            Some_vt(ot_classdef_vacant(image))
        else
            None_vt()
    ) else
        bind_rows(image, s, c.encoding, c.count, c.first, c.maximum)

implement ot_classdef_bind{m}(m, c) = let
    val s = ot_span_lift(c.span)
in
    if m > SZ_MAX_VALUE then
        None_vt()
    else if ot_span_in(m, s) then
        bind_in(m, s, c)
    else
        None_vt()
end
