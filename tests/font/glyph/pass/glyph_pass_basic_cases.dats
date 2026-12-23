#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_single.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/glyph/pass/glyph_pass_contracts.sats"
#include "font/glyph/pass/glyph_pass_single_holder.hats"

fun gsub_single_parse_t(b: !Buf, span: OtSpan, glyphs: int): GsubSingleRead = let
    val () = buf_index_borrow(b)
    val r = gsub_single_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun glyph_pass_single_t(
    b: !Buf,
    table: !GsubSingle,
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val () = buf_index_borrow(b)
    val r = glyph_pass_single(b, table, run, selection)
    val () = buf_unindex_borrow(b)
in
    r
end

fun inspect{n:nat} .<n>. (
    n: int(n),
    run: !GlyphRun(1),
    i: GlyphLinkId,
    selection: GlyphSelection,
    delta: int,
    acc: Nat
): Nat =
    if n = 0 then
        acc
    else let
        val v = glyph_run_query(run, i)
        val d: int =
            case+ selection.kind of
            | GlyphAll() => delta
            | GlyphMasked() => if ieq(i % 2, 1) then delta else 0
        val ok =
            ieq(v.core.glyph, g0int_add(10 + i, d))
                andalso ieq(v.core.sourceStart, i * 2)
                andalso ieq(v.core.sourceEnd, (i + 1) * 2)
                andalso ieq(v.core.cluster, i)
    in
        inspect(n - 1, run, (i + 1), selection, delta, (acc + test_miss(ok)))
    end

fun apply(b: !Buf, t: !GsubSingle, selection: GlyphSelection, matches: int): Nat = let
    var errors: Nat = 0
    val first =
        pass_test_take(glyph_pass_single_t(b, t, pass_test_run(6), selection), 6, matches, errors)
    val () = errors := (errors + (inspect(6, first, 0, selection, 1, 0)))
    val second = pass_test_take(glyph_pass_single_t(b, t, first, selection), 6, matches, errors)
    val () = errors := (errors + (inspect(6, second, 0, selection, 2, 0)))
    val () = glyph_run_dispose(second)
    val empty = pass_test_take(glyph_pass_single_t(b, t, pass_test_run(0), selection), 0, 0, errors)
    val () = glyph_run_dispose(empty)
in
    errors
end

fun disabled(b: !Buf, t: !GsubSingle): Nat = let
    var errors: Nat = 0
    val run = pass_test_take(
        glyph_pass_single_t(b, t, pass_test_run(6), @{kind = GlyphMasked(), mask = 0u}),
        6,
        0,
        errors
    )
    val () = errors := (errors + (inspect(6, run, 0, @{kind = GlyphAll(), mask = 0u}, 0, 0)))
    val () = glyph_run_dispose(run)
in
    errors
end

fun mismatch(b: !Buf): Nat =
    case+ gsub_single_parse_t(b, ot_fixture_span(b), 129) of
    | ~SingleRejected(e) => 1
    | ~SingleAccepted(t) => let
            val+ ~GlyphPassResult(run, status, n, m) =
                glyph_pass_single_t(b, t, pass_test_run(6), @{kind = GlyphAll(), mask = 0u})
            val rejected: bool =
                case+ status of
                | GlyphPassApplied() => false
                | GlyphPassDomain() => true
                | GlyphPassReference() => false
                | GlyphPassCapacity() => false
                | GlyphPassContextSet() => false
                | GlyphPassContextRule() => false
                | GlyphPassContextAction() => false
                | GlyphPassSequence() => false
                | GlyphPassLigatureTable() => false
                | GlyphPassLigatureOffset() => false
                | GlyphPassLigatureRule() => false
            val errors = inspect(6, run, 0, @{kind = GlyphAll(), mask = 0u}, 0, 0)
            val () = glyph_run_dispose(run)
            and () = gsub_single_dispose(t)
        in
            (errors + test_miss(rejected andalso ieq(n, 0) andalso ieq(m, 0)))
        end

fun identity(): Nat = let
    val b = ot_fixture_words("0002 000A 0002 0000 000B 0001 0002 000A 000B")
    val errors = (
        case+ gsub_single_parse_t(b, ot_fixture_span(b), 128) of
        | ~SingleRejected(e) => 1
        | ~SingleAccepted(t) => let
                var e: Nat = 0
                val run = pass_test_take(
                    glyph_pass_single_t(b, t, pass_test_run(3), @{kind = GlyphAll(), mask = 0u}),
                    3,
                    2,
                    e
                )
                val a = glyph_run_query(run, 0)
                and v = glyph_run_query(run, 1)
                and c = glyph_run_query(run, 2)
                val ok =
                    ieq(a.core.glyph, 0) andalso ieq(v.core.glyph, 11) andalso ieq(c.core.glyph, 12)
                val () = glyph_run_dispose(run)
                and () = gsub_single_dispose(t)
            in
                (e + test_miss(ok))
            end
    ): Nat
    val () = buf_free(b)
in
    errors
end

implement pass_test_basic() = let
    val b = ot_fixture_words("0001 0006 0001 0002 0001 000A 0019 0000")
    val errors = (
        case+ gsub_single_parse_t(b, ot_fixture_span(b), 128) of
        | ~SingleRejected(e) => 1
        | ~SingleAccepted(t) => let
                val e =
                    apply(b, t, @{kind = GlyphAll(), mask = 0u}, 6)
                        + apply(b, t, @{kind = GlyphMasked(), mask = 2u}, 3)
                        + disabled(b, t)
                val () = gsub_single_dispose(t)
            in
                e
            end
    ): Nat
    val rejected = mismatch(b)
    val () = buf_free(b)
in
    (errors + ((rejected + identity())))
end
