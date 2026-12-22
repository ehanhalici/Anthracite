staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position_lookup/ot_position_graph_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_stage_types.sats"

(* The run after one lookup: how it went, its live glyphs and the matches (0 and 0 unless ready). *)
datavtype GlyphPositionResult =
    GlyphPositionResult of (GlyphPositioned(0), GlyphPositionStatus, int, int)

datatype PositionTestClasses =
      TestBaseClasses
    | TestMarkClasses

fun position_test_fixture(words: string, classes: PositionTestClasses): Buf
fun position_test_span(b: !Buf): OtSpan
fun position_test_metadata(b: !Buf): GlyphMetadata
fun position_test_run(words: string, errors: &Nat >> _): GlyphPositioned(0)
fun position_test_set(p: !GlyphPositioned(0), node: GlyphLinkId, value: GlyphPosition): void
fun position_test_mask(p: !GlyphPositioned(0), node: GlyphLinkId, mask: uint): void
fun position_test_take(
    result: GlyphPositionResult,
    visited: int,
    matches: int,
    errors: &Nat >> _
): GlyphPositioned(0)
fun position_test_frozen(result: GlyphPositionFinished, errors: &Nat >> _): GlyphPositioned(1)
fun position_test_values{phase:int}(
    p: !GlyphPositioned(phase),
    node: GlyphLinkId,
    xa: int,
    ya: int,
    xo: int,
    yo: int
): [r:nat | r <= 1] int(r)
(* A schedule of the positioning table over the run, by the entry the shaper calls. *)
fun position_test_schedule{n:nat}(
    b: !Buf,
    g: !OtPositionGraph,
    s: !OtShapeSchedule(2, n),
    m: !GlyphMetadata,
    p: GlyphPositioned(0),
    direction: GlyphPositionDirection
): GlyphPositionStageResult
(* One lookup of the graph over the whole run: a schedule of one row. The result holds the live glyphs of
   the run when it was positioned. *)
fun position_test_lookup(
    b: !Buf,
    g: !OtPositionGraph,
    m: !GlyphMetadata,
    p: GlyphPositioned(0),
    lookup: int,
    direction: GlyphPositionDirection
): GlyphPositionResult
(* One lookup over the glyphs that carry a bit of mask. The shaper's entry refuses a masked row, so the
   walk below it is called. *)
fun position_test_masked_lookup(
    b: !Buf,
    g: !OtPositionGraph,
    m: !GlyphMetadata,
    p: GlyphPositioned(0),
    lookup: int,
    mask: uint,
    direction: GlyphPositionDirection
): GlyphPositionResult
fun position_test_scale_cases(): [ne:nat] int(ne)
fun position_test_single_cases(): [ne:nat] int(ne)
fun position_test_pair_cases(): [ne:nat] int(ne)
fun position_test_cursive_cases(): [ne:nat] int(ne)
fun position_test_mark_cases(): [ne:nat] int(ne)
fun position_test_graph_cases(): [ne:nat] int(ne)
fun position_test_lookup_cases(): [ne:nat] int(ne)
fun position_test_lookup_pair_cases(): [ne:nat] int(ne)
fun position_test_lookup_mark_cases(): [ne:nat] int(ne)
fun position_test_lookup_error_cases(): [ne:nat] int(ne)
fun position_test_measure_cases(): [ne:nat] int(ne)
fun position_test_stage_cases(): [ne:nat] int(ne)
fun position_test_fonts(
    latin: string,
    arabic: string,
    unicode: string,
    joining: string
): [ne:nat] int(ne)
fun position_test_normalized(
    latin: string,
    arabic: string,
    unicode: string,
    normalization: string
): [ne:nat] int(ne)
