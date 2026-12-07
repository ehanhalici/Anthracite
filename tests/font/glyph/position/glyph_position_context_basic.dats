#include "font/glyph/position/glyph_position_context_test.hats"
#include "support/test_errors.hats"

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

fun check(root: string, words: string, count: int, second: int): Nat = let
    var errors: Nat = 0
    val b = position_context_fixture(
        root,
        "0001 0000 0001 0008 0001 0008 0001 0020 0001 0001 0005",
        "0001 0000 0001 0008 0001 0008 0001 0040 0001 0001 0006"
    )
    val m = position_test_metadata(b)
    val g = position_context_parse(b, m)
    val p = position_test_take(
        glyph_position_lookup_graph_lookup_t(
            b,
            g,
            m,
            position_test_run(words, errors),
            0,
            position_test_all(),
            PositionLTR()
        ),
        count,
        1,
        errors
    )
    val checked =
        position_test_values(p, 0, 1024, 0, 32, 0) + position_test_values(p, second, 0, 0, 64, 0)
    val () = glyph_position_dispose(p)
    and () = ot_position_graph_dispose(g)
    val () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    (errors + (checked))
end

implement position_context_basic() =
    check(
        "0007 0000 0001 0008 0003 0002 0002 0012 0018 0001 0002 0000 0001 0001 0001 0005 0001 0001 0006",
        "0005 0006",
        2,
        1
    )
        + check(
            "0009 0000 0001 0008 0001 0007 0000 0008 0003 0002 0002 0012 0018 0001 0002 0000 0001 0001 0001 0005 0001 0001 0006",
            "0005 0006",
            2,
            1
        )
        + check(
            "0007 0008 0001 0008 0003 0002 0002 0012 0018 0001 0002 0000 0001 0001 0001 0005 0001 0001 0006",
            "0005 0007 0006",
            3,
            2
        )
