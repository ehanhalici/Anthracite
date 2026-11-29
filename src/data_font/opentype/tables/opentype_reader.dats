#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"

implement ot_span_valid(b, s) =
    ige(s.offset, 0)
        andalso ige(s.length, 0)
        andalso ile(s.offset, bufn_len(b))
        andalso ile(s.length, isub(bufn_len(b), s.offset))

implement ot_glyph_domain_valid(glyphs) = igt(glyphs, 0) andalso ile(glyphs, WORD16_MAX_VALUE)

implement ot_rows_fit(s, header, count, stride) =
    ige(header, 0)
        andalso ile(header, s.length)
        andalso ige(count, 0)
        andalso igt(stride, 0)
        andalso ile(count, idiv(isub(s.length, header), stride))

implement ot_encoding_of(code) =
    case+ code of
    | 1 => Some_vt(OtList())
    | 2 => Some_vt(OtRanges())
    | _ => None_vt()

implement ot_error(reason, s) = @{reason = reason, offset = s.offset}

implement ot_optional_child(parent, relative, floor) =
    if ieq(relative, 0) then
        @{kind = ChildMissing(), span = @{offset = 0, length = 0}}
    else if ilt(relative, floor) orelse ige(relative, parent.length) then
        @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
    else
        @{
            kind = ChildPresent(),
            span = @{offset = iadd(parent.offset, relative), length = isub(parent.length, relative)}
        }

implement ot_child_valid(child) =
    case+ child.kind of
    | ChildMissing() => true
    | ChildPresent() => true
    | ChildInvalid() => false

implement ot_u16n(b, s, relative) = sfnt_u16(b, s.offset + relative)

implement ot_u32n(b, s, relative) = sfnt_u32(b, s.offset + relative)

implement ot_s16n(b, s, relative) = sfnt_s16(b, s.offset + relative)

implement ot_range_n(b, s, index) = let
    val at = 4 + 6 * index
in
    @{first = ot_u16n(b, s, at), last = ot_u16n(b, s, at + 2), value = ot_u16n(b, s, at + 4)}
end

implement ot_range_at_n(b, s, head, index) = let
    val at = head + 6 * index
in
    @{first = ot_u16n(b, s, at), last = ot_u16n(b, s, at + 2), value = ot_u16n(b, s, at + 4)}
end

implement ot_span_in(m, s) =
    if s.offset >= 0 then (
        if s.length >= 0 then (
            if s.offset <= m then
                s.length <= m - s.offset
            else
                false
        ) else
            false
    ) else
        false

implement ot_span_lift(s) = let
    val o = airlock_int(s.offset)
    val l = airlock_int(s.length)
in
    @{offset = o, length = l}
end

implement ot_child_n(parent, relative, floor) =
    if relative = 0 then
        @{kind = ChildMissing(), span = @{offset = 0, length = 0}}
    else if relative < 0 then
        @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
    else if relative < floor then
        @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
    else if relative >= parent.length then
        @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
    else
        @{
            kind = ChildPresent(),
            span = @{offset = parent.offset + relative, length = parent.length - relative}
        }

implement ot_child_dyn{n,o,l}(parent, relative, floor) =
    ot_child_n{n,o,l}(parent, airlock_int(relative), airlock_int(floor))

implement ot_midpoint(lo, hi) = lo + half(hi - lo)

implement ot_u16_row(b, s, at) = let
    val a = airlock_int(at)
in
    if a < 0 then
        @{ok = false, value = 0}
    else if a > s.length - 2 then
        @{ok = false, value = 0}
    else
        @{ok = true, value = ot_u16n(b, s, a)}
end

fun word_bound{n:nat}(b: !BufN(n), s0: OtSpan, at: int): OtWordRead = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        ot_u16_row(b, s, at)
    else
        @{ok = false, value = 0}
end

implement ot_word16(b, s, at) = let
    val () = buf_index_borrow(b)
    val r = word_bound(b, s, at)
    val () = buf_unindex_borrow(b)
in
    r
end
