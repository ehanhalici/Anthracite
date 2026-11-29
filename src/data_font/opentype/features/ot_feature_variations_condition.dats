#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/features/ot_feature_variations_types.sats"
staload "data_font/opentype/features/ot_feature_variations.sats"

(* The coordinate of an axis: at offset 8 when the buffer is exactly a header plus one word per
   axis, else at offset 0; a coordinate outside the buffer is 0. Both reads are proven. *)
fun axis_coord{k,a:nat}(coords: !BufN(k), axis: int(a), count: int): int =
    if axis < count then let
        val len = bufn_len(coords)
        val at0 = 2 * axis
        val at8 = 8 + 2 * axis
    in
        if at8 + 2 <= len then (
            if len = 8 + 2 * count then
                sfnt_s16(coords, at8)
            else if at0 + 2 <= len then
                sfnt_s16(coords, at0)
            else
                0
        ) else if at0 + 2 <= len then
            sfnt_s16(coords, at0)
        else
            0
    end else
        0

implement ot_condition_eval_n{n,o,l,k}(b, span, coords, axisCount) =
    if span.length < 8 then
        false
    else let
        val fmt = ot_u16n(b, span, 0)
        val axis = ot_u16n(b, span, 2)
        val minVal = ot_s16n(b, span, 4)
        val maxVal = ot_s16n(b, span, 6)
        val c = axis_coord(coords, axis, axisCount)
    in
        ieq(fmt, 1) andalso ile(minVal, maxVal) andalso ige(c, minVal) andalso ile(c, maxVal)
    end

(* The offsets lie inside the span (2 + 4*count <= length): each is a proven read. *)
fun all_conditions{n,o,l,c,m,i,k:nat | o + l <= n; 2 + 4 * c <= l; i + m == c} .<m>. (
    m: int(m),
    b: !BufN(n),
    span: OtSpanAt(o, l),
    count: int(c),
    coords: !BufN(k),
    axisCount: int,
    i: int(i)
): bool =
    if m = 0 then
        true
    else let
        val off = ot_u32n(b, span, 2 + 4 * i)
        val child = ot_child_n{n,o,l}(span, off, 2 + 4 * count)
    in
        case+ child.kind of
        | ChildPresent() =>
            if ot_condition_eval_n(b, child.span, coords, axisCount) then
                all_conditions(m - 1, b, span, count, coords, axisCount, i + 1)
            else
                false
        | ChildMissing() => false
        | ChildInvalid() => false
    end

implement ot_condition_set_eval_n{n,k}(b, child, coords, axisCount) =
    case+ child.kind of
    | ChildMissing() => true
    | ChildInvalid() => false
    | ChildPresent() => let
            val span = child.span
        in
            if span.length < 2 then
                false
            else let
                val count = ot_u16n(b, span, 0)
            in
                if span.length < 2 + 4 * count then
                    false
                else
                    all_conditions(count, b, span, count, coords, axisCount, 0)
            end
        end
