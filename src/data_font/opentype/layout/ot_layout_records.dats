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

fn list_unbound():<1> natLte(65535) = let
    val () = println!("event=ot_records status=rejected reason=list_outside_image")
in
    0
end

implement ot_record_list_at(b, s, header) = let
    val cap = bufn_capacity(b)
in
    if header > s.length then let
        val count = list_unbound()
    in
        @{span = s, header = header, count = count}
    end else let
        val count = ot_u16_at(b, s, header - 2)
    in
        @{span = s, header = header, count = count}
    end
end

fn bad_tag():<1> OtTag = let
    val () = println!("event=ot_records status=rejected reason=row_outside_image")
in
    @{code = 0}
end

(* The rows of the list lie inside its span once the row compared. *)
fn record_tag_bound{nb,o,l,h,i:nat | o + l <= nb; o + l <= SZ_MAX; h <= 4; i <= 65535}(
    b: !BufN(nb),
    s: OtSpanAt(o, l),
    h: int(h),
    index: int(i)
):<1> OtTag =
    if h + 6 * index + 4 > s.length then
        bad_tag()
    else
        ot_tag_at_n(b, s, h + 6 * index)

implement ot_record_tag_at(b, r, index) = let
    val cap = bufn_capacity(b)
in
    record_tag_bound(b, r.span, r.header, index)
end

fn child_unbound{m:nat}():<1> OtChildOf(m) = let
    val () = println!("event=ot_records status=rejected reason=row_outside_image")
in
    @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
end

fun record_child_bound
    {nb,m:nat}
    {o,l,h,c,i:nat | o + l <= m; o + l <= SZ_MAX; m <= nb; h <= 4; c <= 65535; i <= 65535}
(b: !BufN(nb), s: OtSpanAt(o, l), h: int(h), c: int(c), index: int(i)):<1> OtChildOf(m) =
    if h + 6 * index + 6 > s.length then
        child_unbound{m}()
    else
        ot_child_at{m,o,l}(s, ot_u16_at(b, s, h + 6 * index + 4), h + 6 * c)

implement ot_record_child_at{nb,m}(b, r, index) = let
    val cap = bufn_capacity(b)
in
    record_child_bound{nb,m}(b, r.span, r.header, r.count, index)
end

(* The index is tested as a uint16; one outside is a row outside the list. *)
implement ot_record_tag{nb,m}(b, r, i) = let
    val cap = bufn_capacity(b)
in
    if i < 0 then
        bad_tag()
    else if i > 65535 then
        bad_tag()
    else
        record_tag_bound(b, r.span, r.header, i)
end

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
):<1> OtRecordIndexOf =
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

fn find_unbound():<1> OtRecordIndexOf = let
    val () = println!("event=ot_record_find status=rejected reason=list_outside_image")
in
    OT_INDEX_MISS
end

(* A list whose rows do not fit its span (never a validated one) is logged and finds nothing. *)
fn find_bound{nb,m:nat}{o,l,h,c:nat | o + l <= m; o + l <= SZ_MAX; m <= nb; h <= 4; c <= 65535}(
    b: !BufN(nb),
    s: OtSpanAt(o, l),
    h: int(h),
    c: int(c),
    tag: OtTag
):<1> OtRecordIndexOf =
    if h + 6 * c > s.length then
        find_unbound()
    else
        find_n(b, @{span = s, header = h, count = c}, tag, 0, c)

implement ot_record_find_in{nb,m}(b, r, tag) = let
    val cap = bufn_capacity(b)
in
    find_bound{nb,m}(b, r.span, r.header, r.count, tag)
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
    ot_child_at{n,o,l}(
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
(b: !BufN(n), r: OtRecordsAt(o, l, h, c), i: int(i), previous: int):<1> Option_vt(OtError) =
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
(b: !BufN(n), r: OtRecordsAt(o, l, h, c), i: int(i), previous: int):<1> bool =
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
