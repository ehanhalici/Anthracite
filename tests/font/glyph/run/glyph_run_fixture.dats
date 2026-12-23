#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "font/glyph/run/glyph_run_contracts.sats"

fun run_test_failed(): GlyphRun(0) = anth_die_box()

implement run_test_updated(s) =
    case+ s of
    | GlyphUpdated() => true
    | GlyphUnchanged() => false
    | GlyphCapacity() => false
    | GlyphNode() => false
    | GlyphDomain() => false
    | GlyphSource() => false
    | GlyphOrder() => false
    | GlyphAssociationError() => false
    | GlyphOverflow() => false

implement run_test_unchanged(s) =
    case+ s of
    | GlyphUpdated() => false
    | GlyphUnchanged() => true
    | GlyphCapacity() => false
    | GlyphNode() => false
    | GlyphDomain() => false
    | GlyphSource() => false
    | GlyphOrder() => false
    | GlyphAssociationError() => false
    | GlyphOverflow() => false

implement run_test_rejected(s) =
    case+ s of
    | GlyphUpdated() => false
    | GlyphUnchanged() => false
    | GlyphCapacity() => true
    | GlyphNode() => true
    | GlyphDomain() => true
    | GlyphSource() => true
    | GlyphOrder() => true
    | GlyphAssociationError() => true
    | GlyphOverflow() => true

implement run_test_take(edit, expected, errors) = let
    val+ ~GlyphRunEdited(run, status) = edit
    val () =
        if expected(status) then
            ()
        else
            errors := (errors + (1))
in
    run
end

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

fun append{n:nat} .<n>. (n: int(n), run: GlyphRun(0), index: Nat, errors: &Nat >> _): GlyphRun(0) =
    if n = 0 then
        run
    else let
        val seed: GlyphSeed = @{
            glyph = glyph_cycle(index),
            scalar = 1576,
            sourceStart = index * 2,
            sourceEnd = (index + 1) * 2,
            cluster = index,
            mask = 3u
        }
        val next = run_test_take(glyph_run_append(run, seed), run_test_updated, errors)
    in
        append(n - 1, next, index + 1, errors)
    end

implement run_test_nominal(capacity, count, errors) = let
    val n = airlock_int(count)
in
    if n < 0 then
        run_test_failed()
    else
        case+ glyph_run_make(3, 128, max(64, n * 2), capacity) of
        | ~GlyphRunRejected(status) => run_test_failed()
        | ~GlyphRunCreated(run) => append(n, run, 0, errors)
end

implement run_test_indices(a, b) = let
    val rows = bufn_make(8)
    val () = bufn_set32(rows, 0, airlock_int(a))
    and () = bufn_set32(rows, 1, airlock_int(b))
in
    rows
end

implement run_test_outputs(a, b) = let
    val rows = bufn_make(8)
    val () = bufn_set32(rows, 0, airlock_int(a))
    and () = bufn_set32(rows, 1, airlock_int(b))
in
    rows
end

implement run_test_nodes(a, b) = let
    val rows = bufn_make(8)
    val () = bufn_set32(rows, 0, airlock_int(a))
    and () = bufn_set32(rows, 1, airlock_int(b))
in
    rows
end
