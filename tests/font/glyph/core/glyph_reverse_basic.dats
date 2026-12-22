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

fun cascade(b: !Buf, t: !OtReverseLookup, m: !GlyphMetadata): Nat = let
    var errors: Nat = 0
    val+ ~GlyphPassResult(r, status, visited, matches) =
        glyph_pass_reverse_t(b, t, m, reverse_pass_run(4, errors), @{kind = GlyphAll(), mask = 0u})
    val a = glyph_run_query(r, 0)
    and c = glyph_run_query(r, 2)
    and last = glyph_run_query(r, 3)
    val ok =
        reverse_pass_ready(status)
            andalso ieq(visited, 4)
            andalso ieq(matches, 3)
            andalso ieq(a.core.glyph, 11)
            andalso ieq(c.core.glyph, 11)
            andalso ieq(last.core.glyph, 11)
            andalso ieq(a.core.sourceStart, 0)
            andalso ieq(a.core.sourceEnd, 1)
            andalso ieq(c.core.cluster, 2)
    val () = glyph_run_dispose(r)
in
    (errors + test_miss(ok))
end

fun empty(b: !Buf, t: !OtReverseLookup, m: !GlyphMetadata): Nat = let
    var errors: Nat = 0
    val+ ~GlyphPassResult(r, status, visited, matches) =
        glyph_pass_reverse_t(b, t, m, reverse_pass_run(0, errors), @{kind = GlyphAll(), mask = 0u})
    val ok = reverse_pass_ready(status) andalso ieq(visited, 0) andalso ieq(matches, 0)
    val () = glyph_run_dispose(r)
in
    (errors + test_miss(ok))
end

implement reverse_pass_basic() = let
    val mb = ligation_test_metadata_bytes()
    val m = ligation_test_metadata(mb)
    val b = reverse_pass_table()
    val t = reverse_pass_parse(b)
    val errors = cascade(b, t, m) + empty(b, t, m)
    val () = ot_reverse_lookup_dispose(t)
    and () = buf_free(b)
    val () = glyph_metadata_dispose(m)
    and () = buf_free(mb)
in
    errors
end
