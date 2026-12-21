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
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"
staload "data_font/opentype/coverage/ot_cov_cache_work.sats"

fn present_in{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: OtGlyphCount,
    remaining: &WorkLeft >> WorkLeft
):<1> OtCoverageRead =
    if s.length < 4 then
        CoverageRejected(ot_error(OtBounds(), s))
    else if not(ot_layout_charge(remaining, ot_u16_at(b, s, 2) + 1)) then
        CoverageRejected(ot_error(OtCapacity(), s))
    else
        ot_coverage_parse_n(b, s, glyphs)

implement ot_cov_cache_parse_child_in(b, child, glyphs, remaining) =
    case+ child.kind of
    | ChildMissing() => CoverageRejected(ot_error(OtBounds(), child.span))
    | ChildInvalid() => CoverageRejected(ot_error(OtBounds(), child.span))
    | ChildPresent() => let
            val s = ot_span_lift(child.span)
        in
            if ot_span_in(bufn_len(b), s) then
                present_in(b, s, glyphs, remaining)
            else
                CoverageRejected(ot_error(OtBounds(), child.span))
        end
