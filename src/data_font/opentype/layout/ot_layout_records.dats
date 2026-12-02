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

fun list_unbound(): natLte(65535) = let
    val () = println!("event=ot_records status=rejected reason=list_outside_image")
in
    0
end

implement ot_record_list_in(b, s0, header) = let
    val s = ot_span_lift(s0)
in
    if not(ot_span_in(bufn_len(b), s)) then
        @{span = s0, header = header, count = list_unbound()}
    else if header < 2 then
        @{span = s0, header = header, count = list_unbound()}
    else if header > s.length then
        @{span = s0, header = header, count = list_unbound()}
    else
        @{span = s0, header = header, count = ot_u16n(b, s, header - 2)}
end

fun bad_tag(): OtTag = let
    val () = println!("event=ot_records status=rejected reason=row_outside_image")
in
    @{code = 0}
end

(* The list bound to the image: its span inside it and its rows inside its span. *)
fun record_tag_bound{n:nat}(b: !BufN(n), r: OtRecordList, index: natLte(65535)): OtTag = let
    val s = ot_span_lift(r.span)
    val h = r.header
in
    if not(ot_span_in(bufn_len(b), s)) then
        bad_tag()
    else if h + 6 * index + 4 > s.length then
        bad_tag()
    else
        ot_tag_at_n(b, s, h + 6 * index)
end

implement ot_record_tag_at(b, r, index) = record_tag_bound(b, r, index)

fun child_unbound(): OtChild = let
    val () = println!("event=ot_records status=rejected reason=row_outside_image")
in
    @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
end

fun record_child_bound{n:nat}(b: !BufN(n), r: OtRecordList, index: natLte(65535)): OtChild = let
    val s = ot_span_lift(r.span)
    val h = r.header
    val c = r.count
in
    if not(ot_span_in(bufn_len(b), s)) then
        child_unbound()
    else if h + 6 * index + 6 > s.length then
        child_unbound()
    else
        ot_optional_child(r.span, ot_u16n(b, s, h + 6 * index + 4), h + 6 * c)
end

implement ot_record_child_at(b, r, index) = record_child_bound(b, r, index)

(* The plain index is lifted here and tested as a uint16; one outside is a row outside the list. *)
implement ot_record_tag(b, r, index) = let
    val i = airlock_int(index)
in
    if i < 0 then
        bad_tag()
    else if i > 65535 then
        bad_tag()
    else
        ot_record_tag_at(b, r, i)
end

implement ot_record_child(b, r, index) = let
    val i = airlock_int(index)
in
    if i < 0 then
        child_unbound()
    else if i > 65535 then
        child_unbound()
    else
        ot_record_child_at(b, r, i)
end

(* Binary search over the rows [lo, hi) of a list whose rows lie inside its span. *)
fun find_n
    {n,o,l,h,c,lo,hi:nat | o + l <= n; h <= 4; c <= 65535; h + 6 * c <= l; lo <= hi; hi <= c}
    .<hi-lo>.
(b: !BufN(n), r: OtRecordsAt(o, l, h, c), tag: OtTag, lo: int(lo), hi: int(hi)): OtRecordIndexOf =
    if lo >= hi then
        OT_INDEX_MISS
    else let
        val mid = ot_midpoint(lo, hi)
        val value = ot_record_tag_n(b, r, mid)
    in
        if tag.code < value.code then
            find_n(b, r, tag, lo, mid)
        else if tag.code > value.code then
            find_n(b, r, tag, mid + 1, hi)
        else
            @{found = true, index = mid}
    end

fun find_unbound(): OtRecordIndexOf = let
    val () = println!("event=ot_record_find status=rejected reason=list_outside_image")
in
    OT_INDEX_MISS
end

(* A list that does not bind (never a validated one) is logged and finds nothing. *)
fun find_bound{n:nat}(b: !BufN(n), r: OtRecordList, tag: OtTag): OtRecordIndexOf = let
    val s = ot_span_lift(r.span)
    val h = r.header
    val c = r.count
in
    if not(ot_span_in(bufn_len(b), s)) then
        find_unbound()
    else if h + 6 * c > s.length then
        find_unbound()
    else
        find_n(b, @{span = s, header = h, count = c}, tag, 0, c)
end

implement ot_record_find_in(b, r, tag) = find_bound(b, r, tag)

(* ---- proven reads of a fitting record list (the parse) ---- *)
implement ot_record_head_n{n,o,l,h}(b, s, header) = let
    val at: int(h - 2) = header - 2
    val count = ot_u16n(b, s, at)
in
    @{span = s, header = header, count = count}
end

implement ot_records_fit(r) = r.header + 6 * r.count <= r.span.length

implement ot_record_code_n(b, r, index) = ot_tag_code_n(b, r.span, r.header + 6 * index)

implement ot_record_tag_n(b, r, index) = ot_tag_at_n(b, r.span, r.header + 6 * index)

implement ot_record_child_n{n,o,l,h,c,i}(b, r, index) =
    ot_child_n{n,o,l}(r.span, ot_u16n(b, r.span, r.header + 6 * index + 4), r.header + 6 * r.count)

fun ordered_n{n,o,l,h,c,i:nat | o + l <= n; h <= 4; c <= 65535; h + 6 * c <= l; i <= c} .<c-i>. (
    b: !BufN(n),
    r: OtRecordsAt(o, l, h, c),
    i: int(i),
    previous: int
): bool =
    if i >= r.count then
        true
    else let
        val code = ot_record_code_n(b, r, i)
        val child = ot_record_child_n(b, r, i)
    in
        if not(ot_tag_valid(code)) orelse code < previous then
            false
        else
            case+ child.kind of
            | ChildMissing() => false
            | ChildInvalid() => false
            | ChildPresent() => ordered_n(b, r, i + 1, code)
    end

fun distinct_n{n,o,l,h,c,i:nat | o + l <= n; h <= 4; c <= 65535; h + 6 * c <= l; i <= c} .<c-i>. (
    b: !BufN(n),
    r: OtRecordsAt(o, l, h, c),
    i: int(i),
    previous: int
): bool =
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

implement ot_records_repeated_n(b, r) = ordered_n(b, r, 0, ~1)

implement ot_records_unique_n(b, r) = ordered_n(b, r, 0, ~1) andalso distinct_n(b, r, 0, ~1)
