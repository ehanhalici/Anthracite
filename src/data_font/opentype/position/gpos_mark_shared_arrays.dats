#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_shared.sats"
staload "data_font/opentype/position/gpos_mark_shared_work.sats"

(* Both coverage totals are the counts the arrays name, the mark records fit their array and name a
   class below the class count, and the rows fit the work budget: the accepted header carries the
   facts of the arrays in its type. *)
fun accepted
    {n,m,o,l,mo,ml,to,tl,a,g:nat |
        m <= n;
        o + l <= m;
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
    marks: OtCoverageInfoOf(a),
    targets: OtCoverageInfoOf(g),
    classes: GposClasses,
    mark: OtSpanAt(mo, ml),
    target: OtSpanAt(to, tl),
    glyphs: Nat
): GposMarkHeaderRead(m) = let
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
            image = image,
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
        m <= SZ_MAX;
        mo + ml <= m;
        mo + ml <= SZ_MAX;
        12 <= l;
        2 <= ml
    }
(
    b: !BufN(n),
    image: int(m),
    s: OtSpanAt(o, l),
    marks: OtCoverageInfoOf(a),
    targets: OtCoverageInfoOf(g),
    classes: GposClasses,
    mark: OtSpanAt(mo, ml),
    glyphs: Nat
): GposMarkHeaderRead(m) = let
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

implement gpos_mark_arrays{n,m,o,l,a,g}(b, image, s, marks, targets, classes, glyphs) = let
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
