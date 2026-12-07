#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_work.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup.sats"

implement ot_position_lookup_info(t) = let
    val+ OtPositionLookup(m, inner) = t
    val+ OtPositionLookupAt(h, a, glyphs, rows) = inner
in
    h
end

implement ot_position_lookup_action(t) = let
    val+ OtPositionLookup(m, inner) = t
    val+ OtPositionLookupAt(h, a, glyphs, rows) = inner
in
    a
end

implement ot_position_lookup_glyphs(t) = let
    val+ OtPositionLookup(m, inner) = t
    val+ OtPositionLookupAt(h, a, glyphs, rows) = inner
in
    glyphs
end

implement ot_position_lookup_dispose_of(t) = let
    val+ ~OtPositionLookupAt(h, a, glyphs, rows) = t
in
    ot_position_tables_dispose(rows)
end

implement ot_position_lookup_dispose(t) = let
    val+ ~OtPositionLookup(m, inner) = t
in
    ot_position_lookup_dispose_of(inner)
end
