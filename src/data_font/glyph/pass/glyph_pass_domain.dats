#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_lookups.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"

implement glyph_pass_ready(status) =
    case+ status of
    | GlyphPassApplied() => true
    | GlyphPassDomain() => false
    | GlyphPassReference() => false
    | GlyphPassCapacity() => false
    | GlyphPassContextSet() => false
    | GlyphPassContextRule() => false
    | GlyphPassContextAction() => false
    | GlyphPassSequence() => false
    | GlyphPassLigatureTable() => false
    | GlyphPassLigatureOffset() => false
    | GlyphPassLigatureRule() => false

implement glyph_pass_domain_check(meta, metadata, glyphs, flags, set, count) = let
    val info = glyph_metadata_info_of(metadata)
in
    if meta.font <> info.font orelse meta.glyphs <> info.glyphs orelse meta.glyphs <> glyphs then
        GlyphPassDomain()
    else if not(glyph_metadata_run_ready_of(metadata, meta))
        orelse not(ot_lookup_dependencies(flags, set, glyph_metadata_capabilities_of(metadata)))
    then
        GlyphPassReference()
    else if meta.live > GLYPH_WORK_BUDGET / (count + 1) then
        GlyphPassCapacity()
    else
        GlyphPassApplied()
end
