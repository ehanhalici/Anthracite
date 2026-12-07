#include "font/glyph/position/glyph_position_context_test.hats"
#include "support/test_errors.hats"
#include "font/opentype/layout/ot_layout_holder.hats"

fun ot_position_graph_parse_t(
    b: !Buf,
    table: !OtLayoutTable(2, 0),
    font: int,
    glyphs: int
): OtPositionGraphRead = let
    val () = buf_index_borrow(b)
    val r = ot_position_graph_parse(b, table, font, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun glyph_position_lookup_graph_lookup_t_bound{nb:nat}(
    b: !BufN(nb),
    graph: !OtPositionGraph,
    metadata: !GlyphMetadata,
    positioned: GlyphPositioned(0),
    lookup: int,
    selection: GlyphSelection,
    direction: GlyphPositionDirection
): GlyphPositionResult = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = metadata
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_position_lookup_graph_lookup(
            b,
            graph,
            inner_,
            positioned,
            lookup,
            selection,
            direction
        )
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_position_lookup_graph_lookup(
            b,
            graph,
            h_,
            positioned,
            lookup,
            selection,
            direction
        )
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_position_lookup_graph_lookup_t(
    b: !Buf,
    graph: !OtPositionGraph,
    metadata: !GlyphMetadata,
    positioned: GlyphPositioned(0),
    lookup: int,
    selection: GlyphSelection,
    direction: GlyphPositionDirection
): GlyphPositionResult = let
    val () = buf_index_borrow(b)
    val r = glyph_position_lookup_graph_lookup_t_bound(
        b,
        graph,
        metadata,
        positioned,
        lookup,
        selection,
        direction
    )
    val () = buf_unindex_borrow(b)
in
    r
end

fun invalid(first: string, second: string, third: string): Nat = let
    val b = position_context_fixture(first, second, third)
    val m = position_test_metadata(b)
    val error: int =
        case+ ot_layout_parse(
            b,
            position_test_span(b),
            OtPositioning(),
            glyph_metadata_capabilities(m)
        ) of
        | ~LayoutRejected(e) => 0
        | ~LayoutAccepted(t) => let
                val result = ot_position_graph_parse_t(b, t, 3, 128)
                val () = ot_layout_dispose(t)
            in
                case+ result of
                | ~PositionGraphRejected(e) => 0
                | ~PositionGraphAccepted(g) => let
                        val () = ot_position_graph_dispose(g)
                    in
                        1
                    end
            end
    val () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    error
end

fun empty(): Nat = let
    var errors: Nat = 0
    val b = position_context_fixture("0007 0000 0000", "0008 0000 0000", "0009 0000 0000")
    val m = position_test_metadata(b)
    val g = position_context_parse(b, m)
    val p = position_test_take(
        glyph_position_lookup_graph_lookup_t(
            b,
            g,
            m,
            position_test_run("0005 0006", errors),
            0,
            position_test_all(),
            PositionLTR()
        ),
        2,
        0,
        errors
    )
    val p = position_test_take(
        glyph_position_lookup_graph_lookup_t(b, g, m, p, 1, position_test_all(), PositionLTR()),
        2,
        0,
        errors
    )
    val p = position_test_take(
        glyph_position_lookup_graph_lookup_t(b, g, m, p, 2, position_test_all(), PositionLTR()),
        2,
        0,
        errors
    )
    val () = glyph_position_dispose(p)
    and () = ot_position_graph_dispose(g)
    val () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    errors
end

fun noop(): Nat = let
    var errors: Nat = 0
    val b = position_context_fixture(
        "0007 0000 0002 000A 0020 0003 0002 0000 000A 0010 0001 0001 0005 0001 0001 0006 0003 0002 0002 0012 0018 0001 0002 0000 0001 0001 0001 0005 0001 0001 0006",
        "0001 0000 0001 0008 0001 0008 0001 0020 0001 0001 0005",
        "0001 0000 0000"
    )
    val m = position_test_metadata(b)
    val g = position_context_parse(b, m)
    val p = position_test_take(
        glyph_position_lookup_graph_lookup_t(
            b,
            g,
            m,
            position_test_run("0005 0006", errors),
            0,
            position_test_all(),
            PositionLTR()
        ),
        2,
        1,
        errors
    )
    val checked = position_test_values(p, 0, 1024, 0, 0, 0)
    val () = glyph_position_dispose(p)
    and () = ot_position_graph_dispose(g)
    val () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    errors + checked
end

implement position_context_cache() =
    empty()
        + noop()
        + invalid(
            "0007 0000 0001 0008 0003 0001 0001 000C 0000 0003 0001 0001 0005",
            "0001 0000 0000",
            "0001 0000 0000"
        )
        + invalid(
            "0007 0000 0001 0008 FFFF",
            "0001 0000 0001 0008 0001 0008 0001 0020 0001 0001 0005",
            "0001 0000 0000"
        )
