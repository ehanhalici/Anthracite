#include "font/glyph/substitution/glyph_substitution_engine_test.hats"
#include "support/test_errors.hats"

fun glyph_substitution_lookup_t_bound{nb:nat}(
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    m: !GlyphMetadata,
    run: GlyphRun(1),
    lookup: int,
    options: GlyphSubstitutionOptions
): GlyphPassResult(1) = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = m
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_substitution_lookup(b, g, inner_, run, lookup, options)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_substitution_lookup(b, g, h_, run, lookup, options)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_substitution_lookup_t(
    b: !Buf,
    g: !OtSubstitutionGraph,
    m: !GlyphMetadata,
    run: GlyphRun(1),
    lookup: int,
    options: GlyphSubstitutionOptions
): GlyphPassResult(1) = let
    val () = buf_index_borrow(b)
    val r = glyph_substitution_lookup_t_bound(b, g, m, run, lookup, options)
    val () = buf_unindex_borrow(b)
in
    r
end

fun check(m: !GlyphMetadata): Nat = let
    var errors: Nat = 0
    val b = substitution_engine_fixture(
        "0005 0000 0002 000A 0020 0003 0002 0000 000A 0010 0001 0001 0005 0001 0001 0006 0003 0002 0002 0012 0018 0001 0002 0000 0001 0001 0001 0005 0001 0001 0006",
        "0001 0000 0001 0008 0001 0006 000A 0001 0001 0005",
        "0001 0000 0000"
    )
    val g = substitution_engine_parse(b)
    val r = substitution_engine_take(
        glyph_substitution_lookup_t(
            b,
            g,
            m,
            ligation_test_run("0005 0006", errors),
            0,
            @{selection = @{kind = GlyphAll(), mask = 0u}, alternate = 1}
        ),
        1,
        errors
    )
    val a = glyph_run_query(r, 0)
    and c = glyph_run_query(r, 1)
    val ok = ieq(a.core.glyph, 5) andalso ieq(c.core.glyph, 6)
    val () = glyph_run_dispose(r)
    and () = ot_substitution_graph_dispose(g)
    and () = buf_free(b)
in
    (errors + test_miss(ok))
end

implement substitution_engine_priority() = let
    val b = ligation_test_metadata_bytes()
    val m = ligation_test_metadata(b)
    val errors = check(m)
    val () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    errors
end
