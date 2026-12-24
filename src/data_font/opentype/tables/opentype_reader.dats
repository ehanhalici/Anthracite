#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"

(* Every + - * / % below proves that its result fits. *)
#include "foundation/arith_strict.hats"

implement ot_encoding_of(code) =
    case+ code of
    | 1 => Some_vt(OtList())
    | 2 => Some_vt(OtRanges())
    | _ => None_vt()

implement ot_reason_code(reason) =
    case+ reason of
    | OtBounds() => 1
    | OtFormat() => 2
    | OtGlyphDomain() => 3
    | OtOrder() => 4
    | OtCoverageIndex() => 5
    | OtPadding() => 6
    | OtReference() => 7
    | OtUnsupported() => 8
    | OtCapacity() => 9

implement ot_error(reason, s) = @{reason = reason, offset = s.offset}

(* The span lies inside the first m bytes: one comparison per bound, the facts are the result's. *)
implement ot_span_in(m, s) =
    if s.offset <= m then
        s.length <= m - s.offset
    else
        false

implement ot_span_lift(s) = let
    val o = s.offset
    and l = s.length
in
    @{offset = o, length = l}
end

implement ot_child_bind{n}{m}(m, c) = let
    val s = ot_span_lift(c.span)
in
    if ot_span_in(m, s) then
        Some_vt(@{kind = c.kind, span = s})
    else
        None_vt()
end

(* ---- the proven readers ---- *)

implement ot_u16_at(b, s, relative) = sfnt_u16_at(b, s.offset + relative)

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

implement ot_optional_child{o,l}(parent, relative, floor) = let
    val child = ot_child_at{o + l,o,l}(parent, relative, floor)
in
    @{kind = child.kind, span = child.span}
end

implement ot_midpoint_at(lo, hi) = lo + (hi - lo) / 2

implement ot_u16_row(b, s, a) =
    if a < 0 then
        OT_WORD_MISS
    else if a > s.length - 2 then
        OT_WORD_MISS
    else let
        val v = ot_u16_at(b, s, a)
    in
        @{ok = true, value = v}
    end
