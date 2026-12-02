#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
#include "foundation/nat_ix.hats"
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

implement gpos_mark_coverage{n,m,o,l,f}(b, s, field, glyphs) = let
    val child = ot_child_at{m,o,l}(s, ot_u16_at(b, s, field), 12)
in
    case+ child.kind of
    | ChildMissing() => CoverageRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => CoverageRejected(ot_error(OtBounds(), s))
    | ChildPresent() => ot_coverage_parse_n(b, child.span, glyphs)
end

fun targets{n,m,o,l,a:nat | m <= n; o + l <= m; m <= SZ_MAX; 12 <= l}(
    b: !BufN(n),
    image: int(m),
    s: OtSpanAt(o, l),
    glyphs: Nat,
    classes: GposClasses,
    marks: OtCoverageInfoOf(a)
): GposMarkHeaderRead(m) =
    case+ gpos_mark_coverage{n,m,o,l,4}(b, s, 4, glyphs) of
    | ~CoverageRejected(e) => MarkHeaderRejected(e)
    | ~CoverageAccepted(c) => gpos_mark_arrays(b, image, s, marks, c, classes, glyphs)

(* The class count is the one word of the header the rest of the parse multiplies by: a zero is
   the format error. *)
fun classes_of{n,m,o,l:nat | m <= n; o + l <= m; m <= SZ_MAX; 12 <= l}(
    b: !BufN(n),
    image: int(m),
    s: OtSpanAt(o, l),
    glyphs: Nat
): GposMarkHeaderRead(m) = let
    val classes = ot_u16_at(b, s, 6)
in
    if classes < 1 then
        MarkHeaderRejected(ot_error(OtFormat(), s))
    else
        case+ gpos_mark_coverage{n,m,o,l,2}(b, s, 2, glyphs) of
        | ~CoverageRejected(e) => MarkHeaderRejected(e)
        | ~CoverageAccepted(c) => targets(b, image, s, glyphs, classes, c)
end

implement gpos_mark_header{n,m,o,l}(b, image, s, glyphs) =
    if s.length < 12 then
        MarkHeaderRejected(ot_error(OtBounds(), s))
    else if not(ot_glyph_domain_valid(glyphs)) then
        MarkHeaderRejected(ot_error(OtGlyphDomain(), s))
    else if ot_u16_at(b, s, 0) != 1 then
        MarkHeaderRejected(ot_error(OtFormat(), s))
    else
        case+ nat_ix(glyphs) of
        | ~None_vt() => let
                val () = println!("event=gpos_mark_header status=rejected reason=negative_glyphs")
            in
                MarkHeaderRejected(ot_error(OtGlyphDomain(), s))
            end
        | ~Some_vt(g) => classes_of(b, image, s, g)
