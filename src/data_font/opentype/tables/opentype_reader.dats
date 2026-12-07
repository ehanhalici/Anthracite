#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"

(* ---- the faces that serve callers whose spans and offsets carry no SZ_MAX bound: their sums are
   the checked ones. They go with those callers; the twins of the strict part below replace them. ---- *)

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

implement ot_midpoint(lo, hi) = lo + half(hi - lo)

(* count rows of stride bytes after header bytes fit in the span. The numbers are a caller's that
   holds no bound (a field of a record it walks): the comparisons order the operations, so the
   difference and the quotient cannot overflow, but the operands carry no index for the solver
   to see it; they stay the plain operators of this unstrict part until the callers are typed. *)
implement ot_rows_fit(s, header, count, stride) =
    if header < 0 then
        false
    else if header > s.length then
        false
    else if count < 0 then
        false
    else if stride <= 0 then
        false
    else
        count <= (s.length - header) / stride

(* ---- strict from here: every + - * / % below proves that its result fits ---- *)
#include "foundation/arith_strict.hats"

implement ot_span_valid(b, s0) = let
    val s = ot_span_lift(s0)
    val m = bufn_len(b)
in
    ot_span_in(m, s)
end

implement ot_glyph_domain_valid(glyphs) = igt(glyphs, 0) andalso ile(glyphs, WORD16_MAX_VALUE)

implement ot_glyph_domain_of(glyphs) = let
    val g = airlock_int(glyphs)
in
    if g > 0 then (if g <= 65535 then g else 0) else 0
end

implement ot_encoding_of(code) =
    case+ code of
    | 1 => Some_vt(OtList())
    | 2 => Some_vt(OtRanges())
    | _ => None_vt()

implement ot_error(reason, s) = @{reason = reason, offset = s.offset}

implement ot_child_valid(child) =
    case+ child.kind of
    | ChildMissing() => true
    | ChildPresent() => true
    | ChildInvalid() => false

(* The span lies inside the first m bytes: one comparison per bound, the facts are the result's. *)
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

(* ---- the proven twins ---- *)

implement ot_u16_at(b, s, relative) =
    bufn_get(b, s.offset + relative) * BYTE_RADIX + bufn_get(b, s.offset + relative + 1)

implement ot_s16_at(b, s, relative) = let
    val v = ot_u16_at(b, s, relative)
in
    if v >= WORD16_SIGN_BIT then
        v - WORD16_MODULUS
    else
        v
end

implement ot_u32_at(b, s, relative) = let
    val hi = ot_u16_at(b, s, relative)
in
    if hi >= WORD16_SIGN_BIT then
        ~1
    else
        hi * WORD16_MODULUS + ot_u16_at(b, s, relative + 2)
end

implement ot_range_row_at(b, s, head, index) = let
    val at = head + 6 * index
in
    @{first = ot_u16_at(b, s, at), last = ot_u16_at(b, s, at + 2), value = ot_u16_at(b, s, at + 4)}
end

implement ot_child_at(parent, relative, floor) =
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

implement ot_midpoint_at(lo, hi) = lo + (hi - lo) / 2

(* The child at a relative offset and floor a parse computes at run time: the comparisons are
   ot_child_n's, the numbers of the caller are lifted here, at the face's entry. *)
implement ot_child_dyn{n,o,l}(parent, relative, floor) =
    ot_child_n{n,o,l}(parent, airlock_int(relative), airlock_int(floor))

implement ot_u16_row(b, s, at0) = let
    val a = airlock_int(at0)
in
    if a < 0 then
        OT_WORD_MISS
    else if a > s.length - 2 then
        OT_WORD_MISS
    else let
        val v = ot_u16n(b, s, a)
    in
        @{ok = true, value = v}
    end
end

fun word_bound{n:nat}(b: !BufN(n), s0: OtSpan, at: int): OtWordRead = let
    val s = ot_span_lift(s0)
    val m = bufn_len(b)
in
    if ot_span_in(m, s) then
        ot_u16_row(b, s, at)
    else
        OT_WORD_MISS
end

implement ot_word16(b, s, at) = let
    val () = buf_index_borrow(b)
    val r = word_bound(b, s, at)
    val () = buf_unindex_borrow(b)
in
    r
end
