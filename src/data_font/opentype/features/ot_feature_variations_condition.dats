#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/features/ot_feature_variations_types.sats"
staload "data_font/opentype/features/ot_feature_variations.sats"

(* A coordinate buffer of exactly a header plus one word per axis: its length less the header
   is twice the axis count. The count is a plain int of the face, so the equation is read as
   its quotient and remainder (no product of it). *)
fn header_sized{r:nat}(rest: int(r), count: natLte(65535)):<1> bool =
    ieq(rest % 2, 0) andalso ieq(rest / 2, count)

(* A normalized axis coordinate, an F2Dot14 word. *)
typedef AxisCoord = [v:int | ~32768 <= v; v <= 32767] int(v)

(* The word of an axis at offset 8 when the buffer is exactly a header plus one word per axis,
   else at offset 0; a coordinate outside the buffer is 0. Both reads are proven. *)
fn axis_word{k,a:nat | a <= 65535}(
    coords: !BufN(k),
    axis: int(a),
    count: natLte(65535)
):<1> AxisCoord = let
    val len = bufn_len(coords)
    val at0 = 2 * axis
    val at8 = 8 + 2 * axis
in
    if at8 + 2 <= len then (
        if header_sized(len - 8, count) then
            sfnt_s16(coords, at8)
        else if at0 + 2 <= len then
            sfnt_s16(coords, at0)
        else
            0
    ) else if at0 + 2 <= len then
        sfnt_s16(coords, at0)
    else
        0
end

fn axis_coord{k,a:nat | a <= 65535}(
    coords: !BufN(k),
    axis: int(a),
    count: natLte(65535)
):<1> AxisCoord =
    if ilt(axis, count) then
        axis_word(coords, axis, count)
    else
        0

implement ot_condition_eval_n{n,o,l,k}(b, span, coords, axisCount) =
    if span.length < 8 then
        false
    else let
        val fmt = ot_u16_at(b, span, 0)
        val axis = ot_u16_at(b, span, 2)
        val minVal = ot_s16_at(b, span, 4)
        val maxVal = ot_s16_at(b, span, 6)
        val c = axis_coord(coords, axis, axisCount)
    in
        ieq(fmt, 1) andalso ile(minVal, maxVal) andalso ige(c, minVal) andalso ile(c, maxVal)
    end

(* The offsets lie inside the span (2 + 4*count <= length): each is a proven read. *)
fun all_conditions
    {n,o,l,c,m,i,k:nat | o + l <= n; o + l <= SZ_MAX; 2 + 4 * c <= l; i + m == c}
    .<m>.
(
    m: int(m),
    b: !BufN(n),
    span: OtSpanAt(o, l),
    count: int(c),
    coords: !BufN(k),
    axisCount: natLte(65535),
    i: int(i)
):<1> OtConditionVerdict = let
    val cap = bufn_capacity(b)
in
    if m = 0 then
        ConditionHolds()
    else let
        val off = ot_u32_at(b, span, 2 + 4 * i)
        val child = ot_child_at{n,o,l}(span, off, 2 + 4 * count)
    in
        case+ child.kind of
        | ChildPresent() =>
            if ot_condition_eval_n(b, child.span, coords, axisCount) then
                all_conditions(m - 1, b, span, count, coords, axisCount, i + 1)
            else
                ConditionFails()
        | ChildMissing() => ConditionFails()
        | ChildInvalid() => ConditionMalformed()
    end
end

(* The set of a record: its count and offsets are read inside the span. *)
fn present_set{n,o,l,k:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    coords: !BufN(k),
    axisCount: natLte(65535)
):<1> OtConditionVerdict =
    if span.length < 2 then
        ConditionMalformed()
    else let
        val count = ot_u16_at(b, span, 0)
    in
        if span.length < 2 + 4 * count then
            ConditionMalformed()
        else
            all_conditions(count, b, span, count, coords, axisCount, 0)
    end

(* An absent set holds for every coordinate. *)
implement ot_condition_set_eval_n{n,k}(b, child, coords, axisCount) =
    case+ child.kind of
    | ChildMissing() => ConditionHolds()
    | ChildInvalid() => ConditionMalformed()
    | ChildPresent() => present_set(b, child.span, coords, axisCount)
