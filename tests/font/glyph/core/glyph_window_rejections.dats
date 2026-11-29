#include "font/glyph/core/glyph_window_test.hats"
#include "support/test_errors.hats"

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

fun allocation(limits: OtContextLimits): Nat =
    case+ glyph_window_make(limits) of
    | ~WindowRejected(status) => if glyph_window_status_valid(status) then 1 else 0
    | ~WindowAllocated(w) => let
            val () = glyph_window_dispose(w)
        in
            1
        end

fun capacity(mb: !Buf, m: !GlyphMetadata): Nat = let
    var errors: Nat = 0
    and remaining: int = 2
    val r = ligation_test_run("0005 000C 0006", errors)
    val w = window_test_make(@{back = 0, input = 2, look = 0})
    val o: GlyphWindowSelection = @{
        flags = ligation_test_flags(8),
        set = 0,
        selection = @{kind = GlyphAll(), mask = 0u}
    }
    val rejected = window_test_gather(mb, m, r, o, 0, w, remaining)
    val failed =
        case+ rejected.status of
        | WindowCapacity() => true
        | WindowReady() => false
        | WindowSkipped() => false
        | WindowDomain() => false
        | WindowReference() => false
    val () = remaining := 3
    val accepted = window_test_gather(mb, m, r, o, 0, w, remaining)
    val meta = glyph_run_meta(r)
    val good =
        failed
            andalso glyph_window_status_valid(accepted.status)
            andalso ieq(remaining, 0)
            andalso ieq(glyph_window_node(w, accepted, 1), 2)
            andalso ieq(glyph_window_node(w, accepted, SIGNED_INT_MAX_VALUE), ~1)
            andalso ieq(meta.live, 3)
    val () = glyph_window_dispose(w)
    and () = glyph_run_dispose(r)
in
    (errors + test_miss(good))
end

fun malformed(b: !Buf, p: !OtContextProgram(1), w: !GlyphContextWindow): Nat = let
    val beyond: GlyphWindowSpan = @{
        status = WindowReady(),
        start = 0,
        count = SIGNED_INT_MAX_VALUE,
        input = 2
    }
    val input: GlyphWindowSpan = @{
        status = WindowReady(),
        start = 0,
        count = 2,
        input = SIGNED_INT_MAX_VALUE
    }
    val a = glyph_window_match_t(b, p, w, beyond)
    and c = glyph_window_match_t(b, p, w, input)
    val ok =
        not(a.matched)
            andalso not(c.matched)
            andalso ieq(glyph_window_node(w, beyond, 0), ~1)
            andalso ieq(glyph_window_node(w, input, 0), ~1)
in
    if ok then 0 else 1
end

fun spans(): Nat = let
    val b = context_fixture(PlainCoverage())
    val errors = (
        case+ ot_context_parse_t(b, ot_fixture_span(b), 128, 3, OtSubstitution(), ContextPlain()) of
        | ~ContextRejected(e) => 1
        | ~ContextAccepted(p) => let
                val w = window_test_make(@{back = 0, input = 2, look = 0})
                val e = malformed(b, p, w)
                val () = glyph_window_dispose(w)
                and () = ot_context_dispose(p)
            in
                e
            end
    ): Nat
    val () = buf_free(b)
in
    errors
end

implement window_test_rejections() = let
    val b = ligation_test_metadata_bytes()
    val m = ligation_test_metadata(b)
    val errors =
        capacity(b, m)
            + spans()
            + allocation(@{back = 0, input = 0, look = 0})
            + allocation(@{
                back = SIGNED_INT_MAX_VALUE,
                input = SIGNED_INT_MAX_VALUE,
                look = SIGNED_INT_MAX_VALUE
            })
    val () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    errors
end
