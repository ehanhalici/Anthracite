#include "font/glyph/core/glyph_unicode_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"

fun glyph_metadata_allows_core_t_bound{nb:nat}(
    b: !BufN(nb),
    metadata: !GlyphMetadata,
    flags: OtLookupFlags,
    set: int,
    core: GlyphCore
): bool = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = metadata
    var core_: GlyphCore = core
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_metadata_allows_core(b, inner_, flags, ot_fixture_glyph(set), core_)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_metadata_allows_core(b, h_, flags, ot_fixture_glyph(set), core_)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_metadata_allows_core_t(
    b: !Buf,
    metadata: !GlyphMetadata,
    flags: OtLookupFlags,
    set: int,
    core: GlyphCore
): bool = let
    val () = buf_index_borrow(b)
    val r = glyph_metadata_allows_core_t_bound(b, metadata, flags, set, core)
    val () = buf_unindex_borrow(b)
in
    r
end

fun kind_code_of(k: GdefGlyphKind): int =
    case+ k of
    | GlyphBase() => 1
    | GlyphMark() => 2
    | GlyphLigature() => 3
    | GlyphUnclassified() => 0
    | GlyphComponent() => 4

fun expected_of(index: int): int =
    if ieq(index, 1) orelse ieq(index, 7) then
        2
    else
        1

fun rows{n:nat} .<n>. (
    left: int(n),
    b: !Buf,
    m: !GlyphMetadata,
    r: !GlyphRun(0),
    index: GlyphLinkId,
    errors: Nat
): Nat =
    if left = 0 then
        errors
    else let
        val row = glyph_run_query(r, index)
        var rc: GlyphCore = row.core
        val p = glyph_metadata_core_property(m, rc)
        val expected = expected_of(index)
        val control = ige(index, 4) andalso ile(index, 6)
        val flags = @{
            rtl = false,
            ignoreBase = false,
            ignoreLigature = false,
            ignoreMarks = true,
            useMarkSet = false,
            attachment = 0
        }
        val allowed = glyph_metadata_allows_core_t(b, m, flags, 0, row.core)
        val ok =
            p.found
                andalso ieq(kind_code_of(p.property.kind), expected)
                andalso ieq(row.core.glyph, 0)
                andalso (row.core.ignorable = control)
                andalso (allowed = ine(expected, 2))
    in
        rows(left - 1, b, m, r, (index + 1), (errors + test_miss(ok)))
    end

fun priority(category: !PropertyMap(6), ignored: !PropertyMap(8)): Nat = let
    val b = ligation_test_metadata_bytes()
    val m = glyph_metadata_unicode(ligation_test_metadata(b))
    var errors: Nat = 0
    val r = unicode_glyph_test_run(category, ignored, errors)
    val row = glyph_run_query(r, 1)
    var core: GlyphCore = row.core
    val () = core.glyph := 5
    val raw = glyph_metadata_property(m, 5)
    and hinted = glyph_metadata_core_property(m, core)
    val ok =
        ieq(kind_code_of(raw.property.kind), kind_code_of(hinted.property.kind))
            andalso ine(kind_code_of(hinted.property.kind), 2)
    val () = glyph_run_dispose(r)
    and () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    (errors + test_miss(ok))
end

implement unicode_glyph_test_properties(category, ignored) = let
    val b = buf_make(1)
    val m = unicode_glyph_test_metadata(b)
    var errors: Nat = 0
    val r = unicode_glyph_test_run(category, ignored, errors)
    val errors = (errors + (rows(8, b, m, r, 0, 0)))
    var rm: GlyphRunMeta = glyph_run_meta(r)
    val ready = glyph_metadata_run_ready(m, rm)
    val classes = glyph_metadata_has_classes(m)
    val () = glyph_run_dispose(r)
    and () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    (errors + ((priority(category, ignored) + test_miss(ready andalso classes))))
end
