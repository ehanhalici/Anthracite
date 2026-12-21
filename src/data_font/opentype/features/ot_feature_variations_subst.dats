#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/features/ot_feature_variations_types.sats"
staload "data_font/opentype/features/ot_feature_variations.sats"

fn missing_child_n{n:nat}():<> OtChildOf(n) =
    @{kind = ChildMissing(), span = @{offset = 0, length = 0}}

(* The records lie inside the span (6 + 6*count <= length): each is a proven read. *)
fun find_subst{n,o,l,c,m,i:nat | o + l <= n; o + l <= SZ_MAX; 6 + 6 * c <= l; i + m == c} .<m>. (
    m: int(m),
    b: !BufN(n),
    span: OtSpanAt(o, l),
    count: int(c),
    target: natLte(65535),
    i: int(i)
):<1> OtChildOf(n) =
    if m = 0 then
        missing_child_n{n}()
    else let
        val fidx = ot_u16_at(b, span, 6 + 6 * i)
    in
        if ieq(fidx, target) then let
            val altOff = ot_u32_at(b, span, 6 + 6 * i + 2)
        in
            ot_child_at{n,o,l}(span, altOff, 6 + 6 * count)
        end else
            find_subst(m - 1, b, span, count, target, i + 1)
    end

fn subst_in{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    substSpan: OtSpanAt(o, l),
    featureIndex: natLte(65535)
):<1> OtChildOf(n) =
    if substSpan.length < 6 then
        missing_child_n{n}()
    else if ot_u16_at(b, substSpan, 0) != 1 then
        missing_child_n{n}()
    else let
        val count = ot_u16_at(b, substSpan, 4)
    in
        if substSpan.length < 6 + 6 * count then
            missing_child_n{n}()
        else
            find_subst(count, b, substSpan, count, featureIndex, 0)
    end

(* The capacity of an image is at most SZ_MAX: the offset sums below add without a check. *)
implement ot_feature_table_subst_find_n{n,o,l}(b, substSpan, featureIndex) = let
    val cap = bufn_capacity(b)
in
    subst_in(b, substSpan, featureIndex)
end
