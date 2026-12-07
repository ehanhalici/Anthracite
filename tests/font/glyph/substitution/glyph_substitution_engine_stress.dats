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

fun child(index: int, count: int): Buf =
    if ieq((index + 1), count) then
        ot_fixture_words("0001 0000 0001 0008 0001 0006 000A 0001 0001 0005")
    else let
        val b = ot_fixture_words("0005 0000 0001 0008 0003 0001 0001 000C 0000 0000 0001 0001 0005")
        val () = ot_fixture_put16(b, 18, (index + 1))
    in
        b
    end

fun append{n:nat} .<n>. (left: int(n), b: &Buf >> Buf, index: int, count: int): void =
    if left = 0 then
        ()
    else let
        val payload = child(index, count)
        val offset = isub(isub(buf_len(b), 8), 14)
        val () = ot_fixture_put16(b, (16 + imul(index, 2)), offset)
        val () = buf_append_at(b, payload, 8, isub(buf_len(payload), 8))
        val () = buf_free(payload)
    in
        append(left - 1, b, (index + 1), count)
    end

fun fixture{c:nat}(count: int(c)): Buf = let
    var b: Buf = ot_fixture_words("0001 0000 000A 000C 000E 0000 0000 0000")
    val () = ot_fixture_put16(b, 14, count)
    val () = buf_extend(b, 24 + 2 * count)
    val () = append(count, b, 0, count)
in
    b
end

implement substitution_engine_stress() = let
    var errors: Nat = 0
    val mb = ligation_test_metadata_bytes()
    val m = ligation_test_metadata(mb)
    val b = fixture(2048)
    val g = substitution_engine_parse(b)
    val run = substitution_engine_take(
        glyph_substitution_lookup_t(
            b,
            g,
            m,
            ligation_test_run("0005", errors),
            0,
            @{selection = @{kind = GlyphAll(), mask = 0u}, alternate = 1}
        ),
        1,
        errors
    )
    val a = glyph_run_query(run, 0)
    val ok =
        ieq(a.core.glyph, 15) andalso ieq(a.core.sourceStart, 0) andalso ieq(a.core.sourceEnd, 2)
    val () = glyph_run_dispose(run)
    and () = ot_substitution_graph_dispose(g)
    and () = buf_free(b)
    val () = glyph_metadata_dispose(m)
    and () = buf_free(mb)
in
    (errors + test_miss(ok))
end
