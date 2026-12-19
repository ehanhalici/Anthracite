#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"
staload "data_font/opentype/position/gpos_pair_work.sats"

implement gpos_pair_coverage{n,o,l,f}(b, s, floor, glyphs) = let
    val cap = bufn_capacity(b)
    val child = ot_child_at{n,o,l}(s, ot_u16_at(b, s, 2), floor)
in
    case+ child.kind of
    | ChildMissing() => CoverageRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => CoverageRejected(ot_error(OtBounds(), s))
    | ChildPresent() => ot_coverage_parse_n(b, child.span, glyphs)
end

implement gpos_pair_info(image, s, c, f, glyphs) =
    @{
        span = s,
        coverage = c,
        formats = f,
        firstClass = ot_classdef_vacant(image),
        secondClass = ot_classdef_vacant(image),
        firstCount = 0,
        secondCount = 0,
        glyphs = glyphs
    }
