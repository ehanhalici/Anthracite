#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "data_font/private/ot_filled_table.hats"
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
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_groups.sats"

implement gpos_ligature_groups_make(count) = let
    val zero: GposLigatureGroup = @{
        span = @{offset = 0, length = 0},
        components = 0,
        start = 0,
        anchors = 0
    }
in
    ot_filled_table_make<GposLigatureGroup>(count, zero)
end

implement gpos_ligature_groups_count(groups) = ot_filled_table_count<GposLigatureGroup>(groups)

implement gpos_ligature_groups_filled(groups) = ot_filled_table_filled<GposLigatureGroup>(groups)

implement gpos_ligature_groups_append(groups, v) =
    ot_filled_table_append<GposLigatureGroup>(groups, v)

implement gpos_ligature_groups_get(groups, index) =
    ot_filled_table_get<GposLigatureGroup>(groups, index)

implement gpos_ligature_groups_dispose(groups) = ot_filled_table_dispose<GposLigatureGroup>(groups)
