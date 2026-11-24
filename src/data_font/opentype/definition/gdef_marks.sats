staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"
fun gdef_marks_parse(b: !Buf,header: GdefHeaderInfo,glyphs: int): GdefMarksRead
fun gdef_mark_contains(b: !Buf,sets: !GdefMarkSets,index: int,glyph: int): bool
fun gdef_mark_contains_n{nb:nat}(b: !BufN(nb),sets: !GdefMarkSets,index: int,glyph: int): bool
(* Number of mark glyph sets; 0 when the table is absent, never negative. *)
fun gdef_mark_set_count(sets: !GdefMarkSets): [n:nat] int(n)
fun gdef_marks_dispose(sets: GdefMarkSets): void
fun gdef_marks_parse_n{n:nat}(b: !BufN(n),header: GdefHeaderInfoOf(n),glyphs: int): GdefMarksRead
