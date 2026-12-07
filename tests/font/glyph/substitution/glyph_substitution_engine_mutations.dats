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

fun multiple(m: !GlyphMetadata): Nat = let
    var errors: Nat = 0
    val b = substitution_engine_fixture(
        "0005 0000 0001 0008 0003 0002 0002 0012 0018 0000 0001 0003 0002 0001 0001 0005 0001 0001 0006",
        "0002 0000 0001 0008 0001 0008 0001 000E 0001 0001 0005 0003 0007 0008 0009",
        "0001 0000 0001 0008 0001 0006 000A 0001 0001 0006"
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
    and c = glyph_run_query(r, 2)
    and d = glyph_run_query(r, 3)
    and last = glyph_run_query(r, 1)
    val meta = glyph_run_meta(r)
    val ok =
        ieq(meta.live, 4)
            andalso ieq(a.core.glyph, 7)
            andalso ieq(c.core.glyph, 8)
            andalso ieq(d.core.glyph, 9)
            andalso ieq(last.core.glyph, 16)
            andalso ieq(a.links.next, 2)
            andalso ieq(c.links.next, 3)
            andalso ieq(d.links.next, 1)
            andalso ieq(c.core.sourceStart, 0)
            andalso ieq(c.core.sourceEnd, 2)
            andalso ieq(last.core.sourceStart, 2)
    val () = glyph_run_dispose(r)
    and () = ot_substitution_graph_dispose(g)
    and () = buf_free(b)
in
    (errors + test_miss(ok))
end

fun ligature(m: !GlyphMetadata): Nat = let
    var errors: Nat = 0
    val b = substitution_engine_fixture(
        "0005 0000 0001 0008 0003 0004 0002 0016 001C 0022 0028 0001 0001 0002 0002 0001 0001 0005 0001 0001 0006 0001 0001 0007 0001 0001 0008",
        "0004 0000 0001 0008 0001 0008 0001 000E 0001 0001 0006 0001 0004 000E 0002 0007",
        "0001 0000 0001 0008 0001 0006 000A 0001 0001 0008"
    )
    val g = substitution_engine_parse(b)
    val r = substitution_engine_take(
        glyph_substitution_lookup_t(
            b,
            g,
            m,
            ligation_test_run("0005 0006 0007 0008", errors),
            0,
            @{selection = @{kind = GlyphAll(), mask = 0u}, alternate = 1}
        ),
        1,
        errors
    )
    val owner = glyph_run_query(r, 1)
    and last = glyph_run_query(r, 3)
    and meta = glyph_run_meta(r)
    val ok =
        ieq(meta.live, 3)
            andalso ieq(owner.core.glyph, 14)
            andalso ieq(last.core.glyph, 18)
            andalso ieq(owner.links.next, 3)
            andalso ieq(owner.core.sourceStart, 2)
            andalso ieq(owner.core.sourceEnd, 6)
    val () = glyph_run_dispose(r)
    and () = ot_substitution_graph_dispose(g)
    and () = buf_free(b)
in
    (errors + test_miss(ok))
end

implement substitution_engine_mutations() = let
    val b = ligation_test_metadata_bytes()
    val m = ligation_test_metadata(b)
    val errors = multiple(m) + ligature(m)
    val () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    errors
end
