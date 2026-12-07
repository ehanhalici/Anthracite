#include "data_font/opentype/shape/ot_shape_internal.hats"

fun merge(a: GlyphSelection, b: GlyphSelection): GlyphSelection =
    case+ a.kind of
    | GlyphAll() => a
    | GlyphMasked() => (
            case+ b.kind of
            | GlyphAll() => b
            | GlyphMasked() => @{kind = GlyphMasked(), mask = a.mask lor b.mask}
        )

fun owner{kind:int}{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    t: !OtLayoutTableOf(kind, m),
    c: &OtShapeContext(kind, m),
    index: int
): GlyphSelection =
    if c.required.found andalso ieq(index, c.required.index) then
        @{kind = GlyphAll(), mask = 0u}
    else let
        val info = ot_layout_table_info(t)
        val features = info.features
    in
        ot_shape_feature_selection(ot_record_tag{nb,m}(b, features, index), c.masks)
    end

(* The owner slots start .. start+left of the plan are proven by the entry row. They are read
   from the last down (the merge is commutative), so the slot index is a difference, which
   needs no bound on the size of the owner table. *)
fun walk{kind:int}{nb,im:nat | im <= nb}{n,m,s,r:nat | s + r <= m} .<r>. (
    left: int(r),
    b: !BufN(nb),
    t: !OtLayoutTableOf(kind, im),
    p: !OtStagePlan(kind, n, m),
    c: &OtShapeContext(kind, im),
    start: int(s),
    selection: GlyphSelection
): GlyphSelection =
    if left = 0 then
        selection
    else let
        val at = left - 1
        val index = ot_plan_owner(p, start, at)
        (* ~1 is a corrupt owner word, already logged: the slot selects nothing. *)
        val selected =
            if index >= 0 then
                owner{kind}{nb,im}(b, t, c, index)
            else
                @{kind = GlyphMasked(), mask = 0u}
    in
        walk{kind}{nb,im}(at, b, t, p, c, start, merge(selection, selected))
    end

implement ot_shape_plan_selection{kind}{n,m,i}{nb,im}(b, t, p, c, index) = let
    val @(start, count) = ot_plan_row(p, index)
in
    walk{kind}{nb,im}(count, b, t, p, c, start, @{kind = GlyphMasked(), mask = 0u})
end

implement ot_shape_plan_cost(p, remaining) = let
    val+ OtStagePlan(entries, owners, count, total) = p
    val left = remaining
in
    if count > left then
        false
    else if total > left - count then
        false
    else let
        val () = remaining := left - count - total
    in
        true
    end
end
