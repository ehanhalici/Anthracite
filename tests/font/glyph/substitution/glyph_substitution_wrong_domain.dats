#include "share/atspre_staload.hats"
staload "mem.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph.sats"
#include "font/opentype/layout/ot_layout_holder.hats"

fun ot_substitution_graph_parse_t(
    b: !Buf,
    table: !OtLayoutTable(1, 0),
    font: int,
    glyphs: int
): OtSubstitutionGraphRead = let
    val () = buf_index_borrow(b)
    val r = ot_substitution_graph_parse(b, table, font, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun illegal(b: !Buf, table: !OtLayoutTable(2, 0)): OtSubstitutionGraphRead =
    ot_substitution_graph_parse_t(b, table, 3, 128)
