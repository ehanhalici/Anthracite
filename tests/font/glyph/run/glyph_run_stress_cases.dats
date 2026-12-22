#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "font/glyph/run/glyph_run_contracts.sats"

fun singles{n:nat} .<n>. (n: int(n), run: GlyphRun(1), index: Nat, errors: &Nat >> _): GlyphRun(1) =
    if n = 0 then
        run
    else let
        val next = run_test_take(glyph_run_single(run, index, 7), run_test_updated, errors)
    in
        singles(n - 1, next, (index + 1), errors)
    end

fun traversal{n:nat} .<n>. (
    n: int(n),
    run: !GlyphRun(1),
    node: GlyphLinkId,
    index: int,
    errors: Nat
): Nat =
    if n = 0 then
        (errors + test_miss(ieq(node, ~1)))
    else let
        val v = glyph_run_query(run, node)
        val found =
            case+ v.kind of
            | GlyphMissing() => false
            | GlyphPresent() => true
        val ok =
            found
                andalso ieq(v.core.glyph, 7)
                andalso ieq(v.core.sourceStart, index * 2)
                andalso ieq(v.core.sourceEnd, (index + 1) * 2)
                andalso ieq(v.core.cluster, index)
    in
        traversal(n - 1, run, v.links.next, (index + 1), (errors + test_miss(ok)))
    end

fun scalar_edits(): Nat = let
    var errors: Nat = 0
    val run = glyph_run_substitute(run_test_nominal(WORD16_SIGN_BIT, WORD16_SIGN_BIT, errors))
    val run = singles(WORD16_SIGN_BIT, run, 0, errors)
    val () = errors := (errors + (traversal(WORD16_SIGN_BIT, run, 0, 0, 0)))
    val () = glyph_run_dispose(run)
in
    errors
end

fun shared{n:nat} .<n>. (n: int(n), run: !GlyphRun(1), node: GlyphLinkId, errors: Nat): Nat =
    if n = 0 then
        (errors + test_miss(ieq(node, ~1)))
    else let
        val v = glyph_run_query(run, node)
        val found =
            case+ v.kind of
            | GlyphMissing() => false
            | GlyphPresent() => true
        val ok =
            found
                andalso ieq(v.core.glyph, 0)
                andalso ieq(v.core.sourceStart, 0)
                andalso ieq(v.core.sourceEnd, 2)
                andalso ieq(v.core.cluster, 7)
    in
        shared(n - 1, run, v.links.next, (errors + test_miss(ok)))
    end

fun expand(run: GlyphRun(0), errors: &Nat >> _): GlyphRun(1) = let
    val seed: GlyphSeed = @{
        glyph = 1,
        scalar = 1576,
        sourceStart = 0,
        sourceEnd = 2,
        cluster = 7,
        mask = 3u
    }
    val run = run_test_take(glyph_run_append(run, seed), run_test_updated, errors)
    val run = glyph_run_substitute(run)
    val output = bufn_make(262140)
    val run = run_test_take(
        glyph_run_multiple(run, 0, output, WORD16_MAX_VALUE),
        run_test_updated,
        errors
    )
    val () = bufn_free(output)
in
    run
end

fun expanded(): Nat =
    case+ glyph_run_make(3, WORD16_MAX_VALUE, 2, WORD16_MAX_VALUE) of
    | ~GlyphRunRejected(status) => 1
    | ~GlyphRunCreated(run) => let
            var errors: Nat = 0
            val run = expand(run, errors)
            val () = errors := (errors + (shared(WORD16_MAX_VALUE, run, 0, 0)))
            val () = glyph_run_dispose(run)
        in
            errors
        end

implement run_test_stress() = scalar_edits() + expanded()
