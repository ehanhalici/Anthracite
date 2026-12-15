staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/position_lookup/ot_position_graph_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "font/opentype/context/ot_context_contracts.sats"
staload "font/glyph/position/glyph_position_contracts.sats"

(* A positioning table that holds the one lookup, then the glyph definitions of classes. *)
fun position_context_single(lookup: string, classes: PositionTestClasses): Buf
fun position_context_fixture(first: string, second: string, third: string): Buf
fun position_context_parse(b: !Buf, m: !GlyphMetadata): OtPositionGraph
fun position_context_basic(): [ne:nat] int(ne)
fun position_context_nested(): [ne:nat] int(ne)
fun position_context_rollback(): [ne:nat] int(ne)
fun position_context_cache(): [ne:nat] int(ne)
fun position_context_stress(): [ne:nat] int(ne)
fun position_context_program(which: ContextFixture): Buf
fun position_context_encodings(): [ne:nat] int(ne)
fun position_context_order(): [ne:nat] int(ne)
