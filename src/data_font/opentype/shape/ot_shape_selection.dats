#include "data_font/opentype/shape/ot_shape_internal.hats"

fun merge(a: GlyphSelection, b: GlyphSelection): GlyphSelection =
    case+ a.kind of
    | GlyphAll() => a
    | GlyphMasked() => (
            case+ b.kind of
            | GlyphAll() => b
            | GlyphMasked() => @{kind = GlyphMasked(), mask = a.mask lor b.mask}
        )

fun owner{nb:nat}{kind:int}(
    b: !BufN(nb),
    t: !OtLayoutTable(kind, 0),
    c: &OtShapeContext(kind),
    index: int
): GlyphSelection =
    if c.required.found andalso ieq(index, c.required.index) then
        @{kind = GlyphAll(), mask = 0u}
    else let
        val info = ot_layout_info(t)
    in
        ot_shape_feature_selection(ot_record_tag(b, info.features, index), c.masks)
    end

(* The owner slots start .. start+left of the plan are proven by the entry row. *)
fun walk{nb:nat}{kind:int}{n,m,s,r,j:nat | s + j + r <= m} .<r>. (
    left: int(r),
    b: !BufN(nb),
    t: !OtLayoutTable(kind, 0),
    p: !OtStagePlan(kind, n, m),
    c: &OtShapeContext(kind),
    start: int(s),
    at: int(j),
    selection: GlyphSelection
): GlyphSelection =
    if left = 0 then
        selection
    else let
        val index = ot_plan_owner(p, start, at)
        (* ~1 is a corrupt owner word, already logged: the slot selects nothing. *)
        val selected =
            if index >= 0 then
                owner(b, t, c, index)
            else
                @{kind = GlyphMasked(), mask = 0u}
    in
        walk(left - 1, b, t, p, c, start, at + 1, merge(selection, selected))
    end

implement ot_shape_plan_selection{kind}{n,m,i}(b, t, p, c, index) = let
    val @(start, count) = ot_plan_row(p, index)
in
    walk(count, b, t, p, c, start, 0, @{kind = GlyphMasked(), mask = 0u})
end

implement ot_shape_plan_cost(p, remaining) = let
    val+ OtStagePlan(entries, owners, count, total) = p
    val cost = iadd(count, total)
in
    if igt(cost, remaining) then
        false
    else let
        val () = remaining := isub(remaining, cost)
    in
        true
    end
end
