#include "font/glyph/substitution/glyph_substitution_engine_test.hats"
#include "support/test_errors.hats"

fun glyph_substitution_lookup_budget_t_bound{nb:nat}(
    b: !BufN(nb),
    g: !OtSubstitutionGraph,
    m: !GlyphMetadata,
    run: GlyphRun(1),
    lookup: int,
    options: GlyphSubstitutionOptions,
    remaining: &int >> int
): GlyphPassResult(1) = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = m
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_substitution_lookup_budget(b, g, inner_, run, lookup, options, remaining)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_substitution_lookup_budget(b, g, h_, run, lookup, options, remaining)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_substitution_lookup_budget_t(
    b: !Buf,
    g: !OtSubstitutionGraph,
    m: !GlyphMetadata,
    run: GlyphRun(1),
    lookup: int,
    options: GlyphSubstitutionOptions,
    remaining: &int >> int
): GlyphPassResult(1) = let
    val () = buf_index_borrow(b)
    val r = glyph_substitution_lookup_budget_t_bound(b, g, m, run, lookup, options, remaining)
    val () = buf_unindex_borrow(b)
in
    r
end

fun check(m: !GlyphMetadata, quota: int): Nat = let
    var errors: Nat = 0
    and remaining: int = quota
    val b = substitution_engine_fixture(
        "0005 0000 0001 0008 0003 0002 0002 0012 0018 0000 0001 0003 0002 0001 0001 0005 0001 0001 0006",
        "0002 0000 0001 0008 0001 0008 0001 000E 0001 0001 0005 0003 0007 0008 0009",
        "0005 0000 0001 0008 0003 0001 0001 000C 0000 0002 0001 0001 0006"
    )
    val g = substitution_engine_parse(b)
    val+ ~GlyphPassResult(r, status, visited, matches) = glyph_substitution_lookup_budget_t(
        b,
        g,
        m,
        ligation_test_run("0005 0006", errors),
        0,
        @{selection = @{kind = GlyphAll(), mask = 0u}, alternate = 1},
        remaining
    )
    val rejected =
        case+ status of
        | GlyphPassReference() => ieq(quota, 4096)
        | GlyphPassCapacity() => ieq(quota, 24)
        | GlyphPassApplied() => false
        | GlyphPassDomain() => false
    val a = glyph_run_query(r, 0)
    and c = glyph_run_query(r, 1)
    and meta = glyph_run_meta(r)
    val ok =
        rejected
            andalso ieq(visited, 0)
            andalso ieq(matches, 0)
            andalso ieq(meta.used, 2)
            andalso ieq(meta.live, 2)
            andalso ieq(a.core.glyph, 5)
            andalso ieq(c.core.glyph, 6)
            andalso ieq(a.links.next, 1)
    val () = glyph_run_dispose(r)
    and () = ot_substitution_graph_dispose(g)
    and () = buf_free(b)
in
    (errors + test_miss(ok))
end

implement substitution_engine_rollback() = let
    val b = ligation_test_metadata_bytes()
    val m = ligation_test_metadata(b)
    val errors = check(m, 4096) + check(m, 24)
    val () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    errors
end
