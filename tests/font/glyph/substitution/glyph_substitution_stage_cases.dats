#include "font/glyph/substitution/glyph_substitution_stage_test.hats"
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

fun glyph_substitution_stage_apply_t_bound{nb:nat}(
    b: !BufN(nb),
    stage: !GlyphSubstitutionStage,
    metadata: !GlyphMetadata,
    run: GlyphRun(1)
): GlyphSubstitutionStageResult = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = metadata
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_substitution_stage_apply(b, stage, inner_, run)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_substitution_stage_apply(b, stage, h_, run)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_substitution_stage_apply_t(
    b: !Buf,
    stage: !GlyphSubstitutionStage,
    metadata: !GlyphMetadata,
    run: GlyphRun(1)
): GlyphSubstitutionStageResult = let
    val () = buf_index_borrow(b)
    val r = glyph_substitution_stage_apply_t_bound(b, stage, metadata, run)
    val () = buf_unindex_borrow(b)
in
    r
end

fun glyph_substitution_stage_budget_t_bound{nb:nat}(
    b: !BufN(nb),
    stage: !GlyphSubstitutionStage,
    metadata: !GlyphMetadata,
    run: GlyphRun(1),
    remaining: &int >> int
): GlyphSubstitutionStageResult = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = metadata
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_substitution_stage_budget(b, stage, inner_, run, remaining)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_substitution_stage_budget(b, stage, h_, run, remaining)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_substitution_stage_budget_t(
    b: !Buf,
    stage: !GlyphSubstitutionStage,
    metadata: !GlyphMetadata,
    run: GlyphRun(1),
    remaining: &int >> int
): GlyphSubstitutionStageResult = let
    val () = buf_index_borrow(b)
    val r = glyph_substitution_stage_budget_t_bound(b, stage, metadata, run, remaining)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ready(status: GlyphPassStatus): bool =
    case+ status of
    | GlyphPassApplied() => true
    | GlyphPassDomain() => false
    | GlyphPassReference() => false
    | GlyphPassCapacity() => false

fun basic(m: !GlyphMetadata): Nat = let
    val b = substitution_stage_fixture("0001 0000 0000")
    val stage = substitution_stage_build(b, m, "ccmp")
    var errors: Nat = 0
    val source = ligation_test_run("0005", errors)
    val+ ~SubStageResult(r, status, applied, matches) =
        glyph_substitution_stage_apply_t(b, stage, m, source)
    val row = glyph_run_query(r, 0)
    val ok =
        ready(status)
            andalso ieq(applied, 3)
            andalso ieq(matches, 2)
            andalso ieq(row.core.glyph, 7)
            andalso ieq(row.core.sourceStart, 0)
            andalso ieq(row.core.sourceEnd, 2)
    val () = glyph_run_dispose(r)
    and () = glyph_substitution_stage_dispose(stage)
    and () = buf_free(b)
in
    (errors + test_miss(ok))
end

fun rollback(m: !GlyphMetadata): Nat = let
    val b = substitution_stage_fixture(
        "0005 0000 0001 0008 0003 0001 0001 000C 0000 0002 0001 0001 0007"
    )
    val stage = substitution_stage_build(b, m, "ccmp")
    var errors: Nat = 0
    val+ ~SubStageResult(r, status, applied, matches) =
        glyph_substitution_stage_apply_t(b, stage, m, ligation_test_run("0005", errors))
    val rejected =
        case+ status of
        | GlyphPassReference() => true
        | GlyphPassApplied() => false
        | GlyphPassCapacity() => false
        | GlyphPassDomain() => false
    val row = glyph_run_query(r, 0)
    val ok = rejected andalso ieq(applied, 0) andalso ieq(matches, 0) andalso ieq(row.core.glyph, 5)
    val () = glyph_run_dispose(r)
    and () = glyph_substitution_stage_dispose(stage)
    and () = buf_free(b)
in
    (errors + test_miss(ok))
end

fun quota(m: !GlyphMetadata): Nat = let
    val b = substitution_stage_fixture("0001 0000 0000")
    val g = substitution_engine_parse(b)
    var errors: Nat = 0
    and remaining: int = 4096
    val first = substitution_engine_take(
        glyph_substitution_lookup_budget_t(
            b,
            g,
            m,
            ligation_test_run("0005", errors),
            0,
            @{selection = @{kind = GlyphAll(), mask = 0u}, alternate = 1},
            remaining
        ),
        1,
        errors
    )
    val limit = (isub(4096, remaining) + 1)
    val () = glyph_run_dispose(first)
    and () = ot_substitution_graph_dispose(g)
    val stage = substitution_stage_build(b, m, "ccmp")
    val () = remaining := limit
    val+ ~SubStageResult(r, status, applied, matches) =
        glyph_substitution_stage_budget_t(b, stage, m, ligation_test_run("0005", errors), remaining)
    val rejected =
        case+ status of
        | GlyphPassCapacity() => true
        | GlyphPassApplied() => false
        | GlyphPassReference() => false
        | GlyphPassDomain() => false
    val row = glyph_run_query(r, 0)
    val ok = rejected andalso ieq(applied, 0) andalso ieq(matches, 0) andalso ieq(row.core.glyph, 5)
    val () = glyph_run_dispose(r)
    and () = glyph_substitution_stage_dispose(stage)
    and () = buf_free(b)
in
    (errors + test_miss(ok))
end

fun empty(m: !GlyphMetadata): Nat = let
    val b = substitution_stage_fixture("0001 0000 0000")
    val stage = substitution_stage_build(b, m, "kern")
    var errors: Nat = 0
    and remaining: int = 0
    val+ ~SubStageResult(r, status, applied, matches) =
        glyph_substitution_stage_budget_t(b, stage, m, ligation_test_run("0005", errors), remaining)
    val row = glyph_run_query(r, 0)
    val ok =
        ready(status)
            andalso ieq(applied, 0)
            andalso ieq(matches, 0)
            andalso ieq(row.core.glyph, 5)
            andalso ieq(remaining, 0)
    val () = glyph_run_dispose(r)
    and () = glyph_substitution_stage_dispose(stage)
    and () = buf_free(b)
in
    (errors + test_miss(ok))
end

implement substitution_stage_cases() = let
    val b = ligation_test_metadata_bytes()
    val m = ligation_test_metadata(b)
    val errors = basic(m) + rollback(m) + quota(m) + empty(m)
    val () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    errors
end
