#include "font/glyph/core/glyph_reverse_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"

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

fun rows{n:nat} .<n>. (left: int(n), run: !GlyphRun(1), node: GlyphLinkId, acc: Nat): Nat =
    if left = 0 then
        acc
    else let
        val row = glyph_run_query(run, node)
        val error = test_miss(ieq(row.core.glyph, 11)
            andalso ieq(row.core.sourceStart, node)
            andalso ieq(row.core.sourceEnd, (node + 1))
            andalso ieq(row.core.cluster, node))
    in
        rows(left - 1, run, (node + 1), (acc + error))
    end

implement reverse_pass_stress() = let
    val mb = ligation_test_metadata_bytes()
    val m = ligation_test_metadata(mb)
    val b = reverse_pass_table()
    val t = reverse_pass_parse(b)
    var errors: Nat = 0
    val+ ~GlyphPassResult(r, status, visited, matches) = glyph_pass_reverse_t(
        b,
        t,
        m,
        reverse_pass_run(WORD16_SIGN_BIT, errors),
        @{kind = GlyphAll(), mask = 0u}
    )
    val ok =
        reverse_pass_ready(status) andalso ieq(visited, WORD16_SIGN_BIT) andalso ieq(matches, 32767)
    val total = (errors + rows(WORD16_SIGN_BIT, r, 0, 0) + test_miss(ok))
    val () = glyph_run_dispose(r)
    and () = ot_reverse_lookup_dispose(t)
    and () = buf_free(b)
    val () = glyph_metadata_dispose(m)
    and () = buf_free(mb)
in
    total
end
