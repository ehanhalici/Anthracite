#include "font/glyph/core/glyph_reverse_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"

fun ot_reverse_lookup_parse_t(b: !Buf, span: OtSpan, glyphs: int): OtReverseLookupRead = let
    val () = buf_index_borrow(b)
    val r = ot_reverse_lookup_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun glyph_pass_reverse_t_bound{nb:nat}(
    b: !BufN(nb),
    t: !OtReverseLookup,
    m: !GlyphMetadata,
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = m
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_pass_reverse(b, t, inner_, run, selection)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_pass_reverse(b, t, h_, run, selection)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_pass_reverse_t(
    b: !Buf,
    t: !OtReverseLookup,
    m: !GlyphMetadata,
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val () = buf_index_borrow(b)
    val r = glyph_pass_reverse_t_bound(b, t, m, run, selection)
    val () = buf_unindex_borrow(b)
in
    r
end

fun check(b: !Buf, m: !GlyphMetadata, expected: int): Nat = let
    val t = reverse_pass_parse(b)
    var errors: Nat = 0
    val+ ~GlyphPassResult(r, status, visited, matches) =
        glyph_pass_reverse_t(b, t, m, reverse_pass_run(2, errors), @{kind = GlyphAll(), mask = 0u})
    val first = glyph_run_query(r, 0)
    val ok =
        reverse_pass_ready(status) andalso ieq(first.core.glyph, expected) andalso ieq(matches, 1)
    val () = glyph_run_dispose(r)
    and () = ot_reverse_lookup_dispose(t)
in
    (errors + test_miss(ok))
end

fun reject(b: !Buf): Nat =
    case+ ot_reverse_lookup_parse_t(b, ot_fixture_span(b), 128) of
    | ~ReverseLookupRejected(e) => 0
    | ~ReverseLookupAccepted(t) => let
            val () = ot_reverse_lookup_dispose(t)
        in
            1
        end

fun priority(m: !GlyphMetadata): Nat = let
    val b = ot_fixture_words(
        "0008 0000 0002 000A 0024 0001 000E 0000 0001 0014 0001 000A 0001 0001 000A 0001 0001 000B 0001 000E 0000 0001 0014 0001 000B 0001 0001 000A 0001 0001 000B"
    )
    val errors = check(b, m, 10)
    val () = ot_fixture_put16(b, 48, 128)
    val invalid = reject(b)
    val () = buf_free(b)
in
    errors + invalid
end

fun extension(m: !GlyphMetadata): Nat = let
    val b = ot_fixture_words(
        "0007 0000 0001 0008 0001 0008 0000 0008 0001 000E 0000 0001 0014 0001 000B 0001 0001 000A 0001 0001 000B"
    )
    val errors = check(b, m, 11)
    val () = ot_fixture_put16(b, 10, 7)
    val invalid = reject(b)
    val () = buf_free(b)
in
    errors + invalid
end

implement reverse_pass_cache() = let
    val mb = ligation_test_metadata_bytes()
    val m = ligation_test_metadata(mb)
    val errors = priority(m) + extension(m)
    val () = glyph_metadata_dispose(m)
    and () = buf_free(mb)
in
    errors
end
