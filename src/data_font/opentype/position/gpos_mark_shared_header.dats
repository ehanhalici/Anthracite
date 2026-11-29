#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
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

implement gpos_mark_coverage{n,o,l,f}(b, s, field, glyphs) = let
    val child = ot_child_dyn{n,o,l}(s, ot_u16n(b, s, field), 12)
in
    case+ child.kind of
    | ChildMissing() => CoverageRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => CoverageRejected(ot_error(OtBounds(), s))
    | ChildPresent() => ot_coverage_parse_n(b, child.span, glyphs)
end

fun targets{n,o,l,a:nat | o + l <= n; 12 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: Nat,
    marks: OtCoverageInfoOf(a)
): GposMarkHeaderRead =
    case+ gpos_mark_coverage(b, s, 4, glyphs) of
    | ~CoverageRejected(e) => MarkHeaderRejected(e)
    | ~CoverageAccepted(c) => gpos_mark_arrays(b, s, marks, c, glyphs)

implement gpos_mark_header{n,o,l}(b, s, glyphs) =
    if s.length < 12 then
        MarkHeaderRejected(ot_error(OtBounds(), s))
    else if not(ot_glyph_domain_valid(glyphs)) then
        MarkHeaderRejected(ot_error(OtGlyphDomain(), s))
    else if ine(ot_u16n(b, s, 0), 1) orelse ieq(ot_u16n(b, s, 6), 0) then
        MarkHeaderRejected(ot_error(OtFormat(), s))
    else
        case+ nat_ix(glyphs) of
        | ~None_vt() => let
                val () = println!("event=gpos_mark_header status=rejected reason=negative_glyphs")
            in
                MarkHeaderRejected(ot_error(OtGlyphDomain(), s))
            end
        | ~Some_vt(g) =>
            case+ gpos_mark_coverage(b, s, 2, g) of
            | ~CoverageRejected(e) => MarkHeaderRejected(e)
            | ~CoverageAccepted(c) => targets(b, s, g, c)
