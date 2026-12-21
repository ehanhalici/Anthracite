#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
#include "foundation/mul_wide.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_shared.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/position/gpos_mark_shared_work.sats"

(* Both coverage totals are the counts the arrays name, the mark records fit their array and name a
   class below the class count, and the rows fit the work budget: the accepted header carries the
   facts of the arrays in its type. *)
fun accepted
    {n,m,o,l,mo,ml,to,tl,a,g:nat |
        m <= n;
        o + l <= m;
        o + l <= SZ_MAX;
        mo + ml <= m;
        mo + ml <= SZ_MAX;
        to + tl <= m;
        to + tl <= SZ_MAX;
        12 <= l;
        2 <= ml;
        2 <= tl
    }
(
    b: !BufN(n),
    image: int(m),
    root: OtSpanAt(o, l),
    marks: OtCoverageBoundOf(m, a),
    targets: OtCoverageBoundOf(m, g),
    classes: GposClasses,
    mark: OtSpanAt(mo, ml),
    target: OtSpanAt(to, tl),
    glyphs: OtGlyphCount
):<1> GposMarkHeaderRead(m) = let
    val markCount = ot_u16_at(b, mark, 0)
    and targetCount = ot_u16_at(b, target, 0)
in
    if markCount != marks.total then
        MarkHeaderRejected(ot_error(OtCoverageIndex(), root))
    else if targetCount != targets.total then
        MarkHeaderRejected(ot_error(OtCoverageIndex(), root))
    else if 2 + 4 * markCount > mark.length then
        MarkHeaderRejected(ot_error(OtBounds(), mark))
    else if not(gpos_mark_records(b, mark, markCount, classes)) then
        MarkHeaderRejected(ot_error(OtReference(), mark))
    else if not(ot_anchor_cache_capacity(markCount)) then
        MarkHeaderRejected(ot_error(OtCapacity(), mark))
    else
        MarkHeaderAccepted(@{
            marks = marks,
            targets = targets,
            markArray = mark,
            targetArray = target,
            classes = classes,
            glyphs = glyphs
        })
end

fun target
    {n,m,o,l,mo,ml,a,g:nat |
        m <= n;
        o + l <= m;
        o + l <= SZ_MAX;
        mo + ml <= m;
        mo + ml <= SZ_MAX;
        12 <= l;
        2 <= ml
    }
(
    b: !BufN(n),
    image: int(m),
    s: OtSpanAt(o, l),
    marks: OtCoverageBoundOf(m, a),
    targets: OtCoverageBoundOf(m, g),
    classes: GposClasses,
    mark: OtSpanAt(mo, ml),
    glyphs: OtGlyphCount
):<1> GposMarkHeaderRead(m) = let
    val child = ot_child_at{m,o,l}(s, ot_u16_at(b, s, 10), 12)
in
    case+ child.kind of
    | ChildMissing() => MarkHeaderRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => MarkHeaderRejected(ot_error(OtBounds(), s))
    | ChildPresent() =>
        if child.span.length < 2 then
            MarkHeaderRejected(ot_error(OtBounds(), child.span))
        else
            accepted(b, image, s, marks, targets, classes, mark, child.span, glyphs)
end

(* Both coverages are parsed from spans inside the image: they are bound to its first m bytes once,
   here, so that no query of them compares again. *)
fn bound{n,m,o,l,a,g:nat | m <= n; o + l <= m; o + l <= SZ_MAX; 12 <= l}(
    b: !BufN(n),
    image: int(m),
    s: OtSpanAt(o, l),
    marks: OtCoverageBoundOf(m, a),
    targets: OtCoverageBoundOf(m, g),
    classes: GposClasses,
    glyphs: OtGlyphCount
):<1> GposMarkHeaderRead(m) = let
    val child = ot_child_at{m,o,l}(s, ot_u16_at(b, s, 8), 12)
in
    case+ child.kind of
    | ChildMissing() => MarkHeaderRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => MarkHeaderRejected(ot_error(OtBounds(), s))
    | ChildPresent() =>
        if child.span.length < 2 then
            MarkHeaderRejected(ot_error(OtBounds(), child.span))
        else
            target(b, image, s, marks, targets, classes, child.span, glyphs)
end

implement gpos_mark_arrays{n,m,o,l,a,g}(b, image, s, marks, targets, classes, glyphs) =
    case+ ot_coverage_bind(image, marks) of
    | ~None_vt() => MarkHeaderRejected(ot_error(OtBounds(), s))
    | ~Some_vt(mb) =>
        case+ ot_coverage_bind(image, targets) of
        | ~None_vt() => MarkHeaderRejected(ot_error(OtBounds(), s))
        | ~Some_vt(tb) => bound(b, image, s, mb, tb, classes, glyphs)

implement gpos_mark_rows{g,c,l}(g, c, l) = let
    val rows = mul_wide_clamped(g, c)
    val wide = g1int2int_int_llint(rows)
in
    if llint_add(llint_add(wide, wide), 2LL) <= g1int2int_int_llint(l) then
        rows
    else
        ~1
end
