#include "font/glyph/core/glyph_reverse_test.hats"

fun ot_reverse_lookup_parse_t(b: !Buf, span: OtSpan, glyphs: int): OtReverseLookupRead = let
    val () = buf_index_borrow(b)
    val r = ot_reverse_lookup_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun reverse_pass_failed(): OtReverseLookup = anth_die_box()

fun reverse_run_failed(): GlyphRun(1) = anth_die_box()

implement reverse_pass_ready(s) =
    case+ s of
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

implement reverse_pass_parse(b) =
    case+ ot_reverse_lookup_parse_t(b, ot_fixture_span(b), 128) of
    | ~ReverseLookupAccepted(t) => t
    | ~ReverseLookupRejected(e) => reverse_pass_failed()

implement reverse_pass_table() =
    ot_fixture_words(
        "0008 0000 0001 0008 0001 000E 0000 0001 0014 0001 000B 0001 0001 000A 0001 0001 000B"
    )

fun append{n:nat} .<n>. (left: int(n), run: GlyphRun(0), i: Nat, errors: &Nat >> _): GlyphRun(0) =
    if left = 0 then
        run
    else let
        val seed: GlyphSeed = @{
            glyph = if left = 1 then 11 else 10,
            scalar = 97,
            sourceStart = i,
            sourceEnd = i + 1,
            cluster = i,
            mask = 1u
        }
        val next = run_test_take(glyph_run_append(run, seed), run_test_updated, errors)
    in
        append(left - 1, next, i + 1, errors)
    end

implement reverse_pass_run(count, errors) = let
    val n = airlock_int(count)
in
    if n >= 0 then (
        case+ glyph_run_make(3, 128, n, n) of
        | ~GlyphRunRejected(e) => reverse_run_failed()
        | ~GlyphRunCreated(r) => glyph_run_substitute(append(n, r, 0, errors))
    ) else let
        val () = println!("event=test_fixture status=rejected reason=negative_count")
    in
        reverse_run_failed()
    end
end
