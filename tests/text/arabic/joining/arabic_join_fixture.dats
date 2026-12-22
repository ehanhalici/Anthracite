#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/arabic/joining/arabic_join_types.sats"
staload "data_text/arabic/joining/arabic_join.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "font/glyph/run/glyph_run_contracts.sats"
staload "text/arabic/joining/arabic_join_contracts.sats"

fun nominal_failed(): GlyphRun(0) = anth_die_box()

fun plan_failed(): ArabicMaskPlan = anth_die_box()

fun copy{c,n,i:nat} .<n>. (n: int(n), source: string, b: !BufN(c), i: int(i)): void =
    if n = 0 then
        ()
    else if i < bufn_capacity(b) then let
        val () = bufn_set(b, i, cstr_byte(source, i))
    in
        copy(n - 1, source, b, i + 1)
    end else
        ()

implement arabic_test_bytes(source) = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val size = (
        case+ strlen_of(source) of
        | ~StrlenFits(k) => k
        | ~StrlenTooLong() => 0
    ): Sz
    val b = bufn_make(max(size, 1))
in
    let
        val () = copy(size, source, b, 0)
        var b = buf_index_close(b)
        val () = buf_extend(b, size)
    in
        b
    end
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

fun append{c,n,i:nat | i + n <= c} .<n>. (
    n: int(n),
    text: !ScalarTextOf(c),
    run: GlyphRun(0),
    i: int(i),
    errors: &Nat >> _
): GlyphRun(0) =
    if n = 0 then
        run
    else let
        val seed: GlyphSeed = @{
            glyph = glyph_cycle(i),
            scalar = scalar_value_at(text, i),
            sourceStart = scalar_start_at(text, i),
            sourceEnd = scalar_end_at(text, i),
            cluster = i,
            mask = 2147483663u
        }
        val next = run_test_take(glyph_run_append(run, seed), run_test_updated, errors)
    in
        append(n - 1, text, next, i + 1, errors)
    end

fun nominal_of{c:nat}(text: !ScalarTextOf(c)): GlyphRun(0) = let
    val count = scalar_count(text)
    val length =
        if count = 0 then
            0
        else
            scalar_end_at(text, count - 1)
in
    case+ glyph_run_make(3, 128, length, count) of
    | ~GlyphRunRejected(status) => nominal_failed()
    | ~GlyphRunCreated(run) => let
            var errors: Nat = 0
            val next = append(count, text, run, 0, errors)
        in
            if ieq(errors, 0) then
                next
            else let
                val () = glyph_run_dispose(next)
            in
                nominal_failed()
            end
        end
end

implement arabic_test_nominal(text) = nominal_of(text)

implement arabic_test_plan() =
    case+ arabic_mask_plan(@{initial = 1u, medial = 2u, final = 4u, isolated = 8u}) of
    | ~ArabicMaskRejected(e) => plan_failed()
    | ~ArabicMaskAccepted(plan) => plan
