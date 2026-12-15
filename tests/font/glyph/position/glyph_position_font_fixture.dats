#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_header.sats"
staload "data_font/opentype/layout/ot_layout_lookups.sats"
staload "data_font/opentype/layout/ot_layout_lookup_header.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup.sats"
staload "font/glyph/position/glyph_position_font_contracts.sats"
#include "font/opentype/layout/ot_layout_holder.hats"

fun position_font_init_failed(): GlyphPositioned(0) = anth_die_box()

implement position_font_initialized(face, run, ppem) =
    case+ glyph_position_initialize(face, run, ppem, ppem) of
    | ~PositionInitialized(p) => p
    | ~PositionRejected(run, s) => let
            val () = glyph_run_dispose(run)
        in
            position_font_init_failed()
        end
