#include "font/glyph/core/glyph_window_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"

fun ot_context_parse_t{kind:int}(
    b: !Buf,
    span: OtSpan,
    glyphs: int,
    lookups: int,
    domain: OtLayoutDomain(kind),
    mode: OtContextMode
): OtContextRead(kind) = let
    val () = buf_index_borrow(b)
    val r = ot_context_parse(b, span, glyphs, lookups, domain, mode)
    val () = buf_unindex_borrow(b)
in
    r
end

fun glyph_window_match_t{kind:int}(
    b: !Buf,
    p: !OtContextProgram(kind),
    w: !GlyphContextWindow,
    span: GlyphWindowSpan
): OtContextMatch(kind) = let
    val () = buf_index_borrow(b)
    val r = glyph_window_match(b, p, w, span)
    val () = buf_unindex_borrow(b)
in
    r
end

fun masked_at{n:nat}(s: !GlyphStorage(n), at: GlyphNode(n)): void = let
    var core: GlyphCore = glyph_storage_core(s, at)
    val () = core.mask := 2u
in
    glyph_storage_set_core(s, at, core)
end

(* A node outside the run is a broken fixture: fail loudly. *)
fun mask(run: !GlyphRun(1), node: int): void = let
    val+ GlyphRun(phase, meta, s) = run
in
    case+ glyph_storage_node(s, airlock_int(node)) of
    | @{found = false, at = _} => anth_die_void()
    | @{found = true, at = at} => masked_at(s, at)
end

fun selected(
    b: !Buf,
    p: !OtContextProgram(1),
    mb: !Buf,
    m: !GlyphMetadata,
    r: !GlyphRun(1),
    expected: int
): Nat = let
    var remaining: WorkLeft = 32
    val w = window_test_make(ot_context_limits(b, p))
    val o: GlyphWindowSelection = @{
        flags = ligation_test_flags(0),
        set = 0,
        selection = @{kind = GlyphMasked(), mask = 1u}
    }
    val span = window_test_gather(mb, m, r, o, 2, w, remaining)
    val result = glyph_window_match_t(b, p, w, span)
    val ok =
        glyph_window_status_valid(span.status)
            andalso ot_context_matched(result.outcome)
            andalso ieq(result.inputCount, expected)
    val () = glyph_window_dispose(w)
in
    if ok then 0 else 1
end

fun parse(
    b: !Buf,
    mb: !Buf,
    m: !GlyphMetadata,
    r: !GlyphRun(1),
    mode: OtContextMode,
    expected: int
): Nat =
    case+ ot_context_parse_t(b, ot_fixture_span(b), 128, 3, OtSubstitution(), mode) of
    | ~ContextRejected(e) => 1
    | ~ContextAccepted(p) => let
            val errors = selected(b, p, mb, m, r, expected)
            val () = ot_context_dispose(p)
        in
            errors
        end

fun surroundings(mb: !Buf, m: !GlyphMetadata): Nat = let
    var errors: Nat = 0
    val r = ligation_test_run("0001 0002 0005 0006 0007 0008", errors)
    val () = mask(r, 0)
    and () = mask(r, 1)
    and () = mask(r, 4)
    and () = mask(r, 5)
    val b = context_fixture(ChainCoverage())
    val e = parse(b, mb, m, r, ContextChained(), 2)
    val () = buf_free(b)
    and () = glyph_run_dispose(r)
in
    (errors + (e))
end

fun shorter(mb: !Buf, m: !GlyphMetadata): Nat = let
    var errors: Nat = 0
    val r = ligation_test_run("0001 0002 0005 0006 0007 0008", errors)
    val () = mask(r, 3)
    val b = ot_fixture_words(
        "0001 0008 0001 000E 0001 0001 0005 0002 0006 0010 0002 0001 0006 0000 0001 0001 0001 0000 0002"
    )
    val e = parse(b, mb, m, r, ContextPlain(), 1)
    val () = buf_free(b)
    val look = ot_fixture_words("0003 0000 0001 000E 0001 0014 0000 0001 0001 0005 0001 0001 0006")
    val next = parse(look, mb, m, r, ContextChained(), 1)
    val () = buf_free(look)
    and () = glyph_run_dispose(r)
in
    (errors + ((e + next)))
end

implement window_test_masks() = let
    val b = ligation_test_metadata_bytes()
    val m = ligation_test_metadata(b)
    val errors = surroundings(b, m) + shorter(b, m)
    val () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    errors
end
