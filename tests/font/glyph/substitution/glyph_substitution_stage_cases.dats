#include "font/glyph/substitution/glyph_substitution_stage_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"

fun ready(status: GlyphPassStatus): bool =
    case+ status of
    | GlyphPassApplied() => true
    | GlyphPassDomain() => false
    | GlyphPassReference() => false
    | GlyphPassCapacity() => false
    | GlyphPassContextSet() => false
    | GlyphPassContextRule() => false
    | GlyphPassContextAction() => false
    | GlyphPassSequence() => false
    | GlyphPassLigatureTable() => false
    | GlyphPassLigatureOffset() => false
    | GlyphPassLigatureRule() => false

fun basic(m: !GlyphMetadata): Nat = let
    val b = substitution_stage_fixture("0001 0000 0000")
    val+ ~SubstitutionTestStage(graph, s) = substitution_stage_build(b, m, "ccmp")
    var errors: Nat = 0
    val source = ligation_test_run("0005", errors)
    val+ ~SubStageResult(r, status, applied, matches) =
        substitution_test_schedule(b, graph, s, m, source)
    val row = glyph_run_query(r, 0)
    val ok =
        ready(status)
            andalso ieq(applied, 3)
            andalso ieq(matches, 2)
            andalso ieq(row.core.glyph, 7)
            andalso ieq(row.core.sourceStart, 0)
            andalso ieq(row.core.sourceEnd, 2)
    val () = glyph_run_dispose(r)
    and () = substitution_test_stage_dispose(SubstitutionTestStage(graph, s))
    and () = buf_free(b)
in
    (errors + test_miss(ok))
end

fun rollback(m: !GlyphMetadata): Nat = let
    val b = substitution_stage_fixture(
        "0005 0000 0001 0008 0003 0001 0001 000C 0000 0002 0001 0001 0007"
    )
    val+ ~SubstitutionTestStage(graph, s) = substitution_stage_build(b, m, "ccmp")
    var errors: Nat = 0
    val+ ~SubStageResult(r, status, applied, matches) =
        substitution_test_schedule(b, graph, s, m, ligation_test_run("0005", errors))
    val rejected =
        case+ status of
        | GlyphPassReference() => true
        | GlyphPassApplied() => false
        | GlyphPassCapacity() => false
        | GlyphPassContextSet() => false
        | GlyphPassContextRule() => false
        | GlyphPassContextAction() => false
        | GlyphPassSequence() => false
        | GlyphPassLigatureTable() => false
        | GlyphPassLigatureOffset() => false
        | GlyphPassLigatureRule() => false
        | GlyphPassDomain() => false
    val row = glyph_run_query(r, 0)
    val ok = rejected andalso ieq(applied, 0) andalso ieq(matches, 0) andalso ieq(row.core.glyph, 5)
    val () = glyph_run_dispose(r)
    and () = substitution_test_stage_dispose(SubstitutionTestStage(graph, s))
    and () = buf_free(b)
in
    (errors + test_miss(ok))
end

fun quota(m: !GlyphMetadata): Nat = let
    val b = substitution_stage_fixture("0001 0000 0000")
    val g = substitution_engine_parse(b)
    var errors: Nat = 0
    and remaining: WorkLeft = 4096
    val first = substitution_engine_take(
        substitution_test_lookup_budget(
            b,
            g,
            m,
            ligation_test_run("0005", errors),
            0,
            @{kind = GlyphAll(), mask = 0u},
            remaining
        ),
        1,
        errors
    )
    (* clamp: the lookup spends at most the 4096 it started with, so the max keeps the type honest *)
    val limit = max(4096 - remaining, 0) + 1
    val () = glyph_run_dispose(first)
    and () = ot_substitution_graph_dispose(g)
    val+ ~SubstitutionTestStage(graph, s) = substitution_stage_build(b, m, "ccmp")
    val () = remaining := limit
    val+ ~SubStageResult(r, status, applied, matches) = substitution_test_schedule_budget(
        b,
        graph,
        s,
        m,
        ligation_test_run("0005", errors),
        remaining
    )
    val rejected =
        case+ status of
        | GlyphPassCapacity() => true
        | GlyphPassContextSet() => true
        | GlyphPassContextRule() => true
        | GlyphPassContextAction() => true
        | GlyphPassSequence() => true
        | GlyphPassLigatureTable() => true
        | GlyphPassLigatureOffset() => true
        | GlyphPassLigatureRule() => true
        | GlyphPassApplied() => false
        | GlyphPassReference() => false
        | GlyphPassDomain() => false
    val row = glyph_run_query(r, 0)
    val ok = rejected andalso ieq(applied, 0) andalso ieq(matches, 0) andalso ieq(row.core.glyph, 5)
    val () = glyph_run_dispose(r)
    and () = substitution_test_stage_dispose(SubstitutionTestStage(graph, s))
    and () = buf_free(b)
in
    (errors + test_miss(ok))
end

fun empty(m: !GlyphMetadata): Nat = let
    val b = substitution_stage_fixture("0001 0000 0000")
    val+ ~SubstitutionTestStage(graph, s) = substitution_stage_build(b, m, "kern")
    var errors: Nat = 0
    and remaining: WorkLeft = 0
    val+ ~SubStageResult(r, status, applied, matches) = substitution_test_schedule_budget(
        b,
        graph,
        s,
        m,
        ligation_test_run("0005", errors),
        remaining
    )
    val row = glyph_run_query(r, 0)
    val ok =
        ready(status)
            andalso ieq(applied, 0)
            andalso ieq(matches, 0)
            andalso ieq(row.core.glyph, 5)
            andalso ieq(remaining, 0)
    val () = glyph_run_dispose(r)
    and () = substitution_test_stage_dispose(SubstitutionTestStage(graph, s))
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
