#include "font/glyph/core/glyph_unicode_test.hats"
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

fun table(): Buf =
    substitution_engine_fixture(
        "0001 0008 0001 0008 0001 0006 0001 0001 0001 0000",
        "0001 0000 0000",
        "0001 0000 0000"
    )

fun rows{n:nat} .<n>. (left: int(n), r: !GlyphRun(1), index: int, errors: Nat): Nat =
    if left = 0 then
        errors
    else let
        val row = glyph_run_query(r, index)
        val expected =
            if ieq(index, 1) orelse ieq(index, 7) then
                0
            else
                1
        val ok =
            ieq(row.core.glyph, expected)
                andalso ieq(row.core.sourceStart, imul(index, 4))
                andalso ieq(row.core.sourceEnd, imul((index + 1), 4))
    in
        rows(left - 1, r, (index + 1), (errors + test_miss(ok)))
    end

fun applied(category: !PropertyMap(6), ignored: !PropertyMap(8)): Nat = let
    val b = table()
    val g = substitution_engine_parse(b)
    val m = unicode_glyph_test_metadata(b)
    var errors: Nat = 0
    val source = glyph_run_substitute(unicode_glyph_test_run(category, ignored, errors))
    val r = substitution_engine_take(
        glyph_substitution_lookup_t(
            b,
            g,
            m,
            source,
            0,
            @{selection = @{kind = GlyphAll(), mask = 0u}, alternate = 1}
        ),
        6,
        errors
    )
    val errors = (errors + (rows(8, r, 0, 0)))
    val () = glyph_run_dispose(r)
    and () = glyph_metadata_dispose(m)
    and () = ot_substitution_graph_dispose(g)
    and () = buf_free(b)
in
    errors
end

fun unprepared(): Nat = let
    val b = table()
    val g = substitution_engine_parse(b)
    val m = unicode_glyph_test_metadata(b)
    var errors: Nat = 0
    val source = glyph_run_substitute(run_test_nominal(2, 1, errors))
    val+ ~GlyphPassResult(r, status, visited, matches) = glyph_substitution_lookup_t(
        b,
        g,
        m,
        source,
        0,
        @{selection = @{kind = GlyphAll(), mask = 0u}, alternate = 1}
    )
    val rejected =
        case+ status of
        | GlyphPassReference() => true
        | GlyphPassApplied() => false
        | GlyphPassDomain() => false
        | GlyphPassCapacity() => false
    val ok = rejected andalso ieq(visited, 0) andalso ieq(matches, 0)
    val () = glyph_run_dispose(r)
    and () = glyph_metadata_dispose(m)
    and () = ot_substitution_graph_dispose(g)
    and () = buf_free(b)
in
    (errors + test_miss(ok))
end

fun ligature(category: !PropertyMap(6), ignored: !PropertyMap(8)): Nat = let
    val b = buf_make(1)
    val m = unicode_glyph_test_metadata(b)
    var errors: Nat = 0
    val source = glyph_run_substitute(unicode_glyph_test_run(category, ignored, errors))
    val nodes = run_test_nodes(0, 2)
    val r = run_test_take(glyph_run_ligate(source, nodes, 2, 5), run_test_updated, errors)
    val row = glyph_run_query(r, 0)
    var rc: GlyphCore = row.core
    val p = glyph_metadata_core_property(m, rc)
    val kind =
        case+ p.property.kind of
        | GlyphLigature() => true
        | GlyphUnclassified() => false
        | GlyphBase() => false
        | GlyphMark() => false
        | GlyphComponent() => false
    var rm: GlyphRunMeta = glyph_run_meta(r)
    val ok = kind andalso not(row.core.ignorable) andalso glyph_metadata_run_ready(m, rm)
    val () = glyph_run_dispose(r)
    and () = bufn_free(nodes)
    and () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    (errors + test_miss(ok))
end

fun kind_code(kind: GdefGlyphKind): int =
    case+ kind of
    | GlyphUnclassified() => 0
    | GlyphBase() => 1
    | GlyphLigature() => 2
    | GlyphMark() => 3
    | GlyphComponent() => 4

fun expanded(r: !GlyphRun(1), node: int, expected: GdefGlyphKind, ignored: bool): bool = let
    val row = glyph_run_query(r, node)
    val kind = ieq(kind_code(expected), kind_code(row.core.unicodeKind))
in
    kind andalso (row.core.ignorable = ignored)
end

fun multiple(category: !PropertyMap(6), ignored: !PropertyMap(8)): Nat = let
    var errors: Nat = 0
    val output = run_test_outputs(7, 8)
    val r = glyph_run_substitute(unicode_glyph_test_run(category, ignored, errors))
    val r = run_test_take(glyph_run_multiple(r, 1, output, 2), run_test_updated, errors)
    val marks = expanded(r, 1, GlyphMark(), false) andalso expanded(r, 8, GlyphMark(), false)
    val r = run_test_take(glyph_run_multiple(r, 5, output, 2), run_test_updated, errors)
    val controls = expanded(r, 5, GlyphBase(), true) andalso expanded(r, 9, GlyphBase(), true)
    val () = glyph_run_dispose(r)
    and () = bufn_free(output)
in
    (errors + test_miss(marks andalso controls))
end

fun split_ligature(category: !PropertyMap(6), ignored: !PropertyMap(8)): Nat = let
    var errors: Nat = 0
    val output = run_test_outputs(7, 8)
    val nodes = run_test_nodes(0, 2)
    val r = glyph_run_substitute(unicode_glyph_test_run(category, ignored, errors))
    val r = run_test_take(glyph_run_ligate(r, nodes, 2, 5), run_test_updated, errors)
    val r = run_test_take(glyph_run_multiple(r, 0, output, 2), run_test_updated, errors)
    val ok = expanded(r, 0, GlyphBase(), false) andalso expanded(r, 8, GlyphBase(), false)
    val () = glyph_run_dispose(r)
    and () = bufn_free(output)
    and () = bufn_free(nodes)
in
    (errors + test_miss(ok))
end

implement unicode_glyph_test_substitution(category, ignored) =
    applied(category, ignored)
        + unprepared()
        + ligature(category, ignored)
        + multiple(category, ignored)
        + split_ligature(category, ignored)
