#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "font/glyph/run/glyph_run_contracts.sats"
staload "font/glyph/pass/glyph_pass_contracts.sats"

fun pass_test_failed(): GlyphRun(1) = anth_die_box()

fun glyph_cycle(i: int): natLte(65535) = let
    val g = airlock_int(i % 16)
in
    if g < 0 then
        10
    else if g > 15 then
        10
    else
        10 + g
end

fun append{n:nat} .<n>. (n: int(n), run: GlyphRun(0), i: Nat, errors: &Nat >> _): GlyphRun(0) =
    if n = 0 then
        run
    else let
        val seed: GlyphSeed = @{
            glyph = glyph_cycle(i),
            scalar = 1576,
            sourceStart = i * 2,
            sourceEnd = (i + 1) * 2,
            cluster = i,
            mask = if ieq(i % 2, 0) then 1u else 2u
        }
        val next = run_test_take(glyph_run_append(run, seed), run_test_updated, errors)
    in
        append(n - 1, next, i + 1, errors)
    end

implement pass_test_run(count) =
    case+ glyph_run_make(3, 128, count * 2, count + 4) of
    | ~GlyphRunRejected(status) => pass_test_failed()
    | ~GlyphRunCreated(run) => let
            val n = airlock_int(count)
        in
            if n < 0 then let
                val () = glyph_run_dispose(run)
            in
                pass_test_failed()
            end else let
                var errors: Nat = 0
                val result = append(n, run, 0, errors)
            in
                if ieq(errors, 0) then
                    glyph_run_substitute(result)
                else let
                    val () = glyph_run_dispose(result)
                in
                    pass_test_failed()
                end
            end
        end

implement pass_test_take(result, visited, matches, errors) = let
    val+ ~GlyphPassResult(run, status, n, m) = result
    val applied: bool =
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
    val () =
        if applied andalso ieq(n, visited) andalso ieq(m, matches) then
            ()
        else
            errors := (errors + (1))
in
    run
end
