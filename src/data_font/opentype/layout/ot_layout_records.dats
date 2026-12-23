#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_tags.sats"
staload "data_font/opentype/layout/ot_layout_records.sats"

(* Binary search over the rows [lo, hi) of a list whose rows lie inside its span. *)
fun find_n
    {n,o,l,h,c,lo,hi:nat |
        o + l <= n;
        o + l <= SZ_MAX;
        h <= 4;
        c <= 65535;
        h + 6 * c <= l;
        lo <= hi;
        hi <= c
    }
    .<hi-lo>.
(
    b: !BufN(n),
    r: OtRecordsAt(o, l, h, c),
    tag: OtTag,
    lo: int(lo),
    hi: int(hi)
):<1> OtRecordIndexOf(c) =
    if lo >= hi then
        OT_INDEX_MISS
    else let
        val mid = ot_midpoint_at(lo, hi)
        val value = ot_record_tag_n(b, r, mid)
    in
        if tag.code < value.code then
            find_n(b, r, tag, lo, mid)
        else if tag.code > value.code then
            find_n(b, r, tag, mid + 1, hi)
        else
            @{found = true, index = mid}
    end

implement ot_record_find_n(b, r, tag) = let
    val cap = bufn_capacity(b)
in
    find_n(b, r, tag, 0, r.count)
end

(* ---- proven reads of a fitting record list (the parse) ---- *)
implement ot_record_head_n{n,o,l,h}(b, s, header) = let
    val cap = bufn_capacity(b)
    val cap = bufn_capacity(b)
    val at: int(h - 2) = header - 2
    val count = ot_u16_at(b, s, at)
in
    @{span = s, header = header, count = count}
end

implement ot_records_fit(r) = r.header + 6 * r.count <= r.span.length

implement ot_record_code_n(b, r, index) = ot_tag_code_n(b, r.span, r.header + 6 * index)

implement ot_record_tag_n(b, r, index) = ot_tag_at_n(b, r.span, r.header + 6 * index)

implement ot_record_child_n{n,o,l,h,c,i}(b, r, index) = let
    val cap = bufn_capacity(b)
in
    ot_child_at{o + l,o,l}(
        r.span,
        ot_u16_at(b, r.span, r.header + 6 * index + 4),
        r.header + 6 * r.count
    )
end

(* A record out of order, with an invalid tag or without its child is an order error of the list. *)
fn order_error{o,l,h,c:nat}(r: OtRecordsAt(o, l, h, c)):<> Option_vt(OtError) =
    Some_vt(ot_error(OtOrder(), r.span))

fun ordered_n
    {n,o,l,h,c,i:nat | o + l <= n; o + l <= SZ_MAX; h <= 4; c <= 65535; h + 6 * c <= l; i <= c}
    .<c-i>.
(b: !BufN(n), r: OtRecordsAt(o, l, h, c), i: int(i), previous: OtTagCode):<1> Option_vt(OtError) =
    if i >= r.count then
        None_vt()
    else let
        val code = ot_record_code_n(b, r, i)
        val child = ot_record_child_n(b, r, i)
    in
        if not(ot_tag_valid(code)) orelse code < previous then
            order_error(r)
        else
            case+ child.kind of
            | ChildMissing() => order_error(r)
            | ChildInvalid() => order_error(r)
            | ChildPresent() => ordered_n(b, r, i + 1, code)
    end

fun distinct_n
    {n,o,l,h,c,i:nat | o + l <= n; o + l <= SZ_MAX; h <= 4; c <= 65535; h + 6 * c <= l; i <= c}
    .<c-i>.
(b: !BufN(n), r: OtRecordsAt(o, l, h, c), i: int(i), previous: OtTagCode):<1> bool =
    if i >= r.count then
        true
    else let
        val code = ot_record_code_n(b, r, i)
    in
        if code <= previous then
            false
        else
            distinct_n(b, r, i + 1, code)
    end

implement ot_records_repeated_n(b, r) = let
    val cap = bufn_capacity(b)
in
    ordered_n(b, r, 0, ~1)
end

implement ot_records_unique_n(b, r) = let
    val cap = bufn_capacity(b)
in
    case+ ordered_n(b, r, 0, ~1) of
    | ~Some_vt(e) => Some_vt(e)
    | ~None_vt() =>
        if distinct_n(b, r, 0, ~1) then
            None_vt()
        else
            order_error(r)
end
