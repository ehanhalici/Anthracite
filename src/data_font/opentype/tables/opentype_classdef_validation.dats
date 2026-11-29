#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"

(* The rows were proven inside the span by the count test: every read is a proven index. *)
fun list_maximum{n,o,l,c,i:nat | o + l <= n; 6 + 2 * c <= l; i <= c} .<c-i>. (
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    i: int(i),
    maximum: int
): int =
    if i >= count then
        maximum
    else let
        val value = ot_u16n(b, s, 6 + 2 * i)
    in
        list_maximum(b, s, count, i + 1, imax(maximum, value))
    end

fun parse_list{n,o,l:nat | o + l <= n; 4 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int
): OtClassRead =
    if s.length < 6 then
        ClassRejected(ot_error(OtBounds(), s))
    else let
        val first = ot_u16n(b, s, 2)
        val count = ot_u16n(b, s, 4)
    in
        if 6 + 2 * count > s.length then
            ClassRejected(ot_error(OtBounds(), s))
        else if igt(first, glyphs) orelse igt(count, isub(glyphs, first)) then
            ClassRejected(ot_error(OtGlyphDomain(), s))
        else
            ClassAccepted(@{
                span = s,
                encoding = OtList(),
                count = count,
                first = first,
                maximum = list_maximum(b, s, count, 0, 0)
            })
    end

fun ranges_maximum{n,o,l,c,i:nat | o + l <= n; 4 + 6 * c <= l; i <= c} .<c-i>. (
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    i: int(i),
    previous: int,
    maximum: int,
    glyphs: int
): int =
    if i >= count then
        maximum
    else let
        val row = ot_range_n(b, s, i)
        val first = row.first
        and last = row.last
    in
        if ile(first, previous) orelse ige(last, glyphs) then
            ~1
        else if last < first then
            ~1
        else
            ranges_maximum(b, s, count, i + 1, last, imax(maximum, row.value), glyphs)
    end

fun parse_ranges{n,o,l:nat | o + l <= n; 4 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int
): OtClassRead = let
    val count = ot_u16n(b, s, 2)
in
    if 4 + 6 * count > s.length then
        ClassRejected(ot_error(OtBounds(), s))
    else let
        val maximum = ranges_maximum(b, s, count, 0, ~1, 0, glyphs)
    in
        if ilt(maximum, 0) then
            ClassRejected(ot_error(OtOrder(), s))
        else
            ClassAccepted(@{
                span = s,
                encoding = OtRanges(),
                count = count,
                first = 0,
                maximum = maximum
            })
    end
end

fun parse_encoding{n,o,l:nat | o + l <= n; 4 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int
): OtClassRead =
    case+ ot_encoding_of(ot_u16n(b, s, 0)) of
    | ~None_vt() => ClassRejected(ot_error(OtFormat(), s))
    | ~Some_vt(encoding) =>
        case+ encoding of
        | OtList() => parse_list(b, s, glyphs)
        | OtRanges() => parse_ranges(b, s, glyphs)

implement ot_classdef_parse_n(b, s, glyphs) =
    if s.length < 4 then
        ClassRejected(ot_error(OtBounds(), s))
    else if not(ot_glyph_domain_valid(glyphs)) then
        ClassRejected(ot_error(OtGlyphDomain(), s))
    else
        parse_encoding(b, s, glyphs)

fun parse_bound{n:nat}(b: !BufN(n), s0: OtSpan, glyphs: int): OtClassRead = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        ot_classdef_parse_n(b, s, glyphs)
    else
        ClassRejected(ot_error(OtBounds(), s0))
end

implement ot_classdef_parse(b, s, glyphs) = let
    val () = buf_index_borrow(b)
    val r = parse_bound(b, s, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end
