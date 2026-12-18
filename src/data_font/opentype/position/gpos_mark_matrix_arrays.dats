#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_shared.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix_work.sats"

(* A target row is the classes' attachment offsets, 2 bytes each: the row count is the product of
   two uint16, proven to fit by the rows' end inside the target array (gpos_mark_rows). *)
implement gpos_mark_matrix_validate(info) = let
    val array = info.targetArray
    val rows = gpos_mark_rows(info.targets.total, info.classes, array.length)
in
    if rows < 0 then
        MarkMatrixHeaderRejected(ot_error(OtBounds(), array))
    else if not(ot_anchor_cache_capacity(rows)) then
        MarkMatrixHeaderRejected(ot_error(OtCapacity(), array))
    else
        MarkMatrixHeaderAccepted(info, rows)
end
