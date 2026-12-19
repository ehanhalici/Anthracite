#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"
#include "foundation/saturating.hats"
staload "data_font/native/text/native_text_analysis.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_text/bidi/bidi_types.sats"

fn analyze{b:bool}{l:nat}(
    state: !option_vt(FontTextSession, b),
    source: !Buf,
    length: int(l)
):<1> NativeAnalysisRead =
    case+ state of
    | None_vt() => NativeAnalysisRejected(@{reason = AnalysisSpan(), detail = length})
    | Some_vt(session) => let
            val+ FontTextSession(assets, cache, p, a, m, spare) = session
        in
            native_text_analyze(assets, source, length, AutoLtr())
        end

implement font_text_paragraph_analysis(f, source, length) = let
    val state = font_text_take(f)
    val result = analyze(state, source, length)
    val () = font_text_put(f, state)
in
    result
end

fn shaped(
    f: !Font,
    assets: !NativeTextAssets,
    parent: !NativeTextAnalysis,
    start: int,
    finish: int,
    options: FontSpanOptions
):<1> FontSpanRead =
    case+ native_text_analysis_window(parent, start, finish) of
    | ~NativeAnalysisRejected(error) => FontSpanRejected(SpanParagraph())
    | ~NativeAnalysisAccepted(window) =>
        font_span_from_analysis(f, assets, window, saturating_diff(finish, start), options)

fn line{b:bool}(
    f: !Font,
    state: !option_vt(FontTextSession, b),
    parent: !NativeTextAnalysis,
    start: int,
    finish: int
):<1> FontSpanRead =
    case+ state of
    | None_vt() => FontSpanRejected(SpanContext())
    | Some_vt(session) => let
            val+ FontTextSession(assets, cache, primary, fallback, metrics, spare) = session
            val px = font_get_px(f)
            val options: FontSpanOptions = @{
                primary = primary,
                fallback = fallback,
                scale = @{xPpem = px, yPpem = px}
            }
        in
            shaped(f, assets, parent, start, finish, options)
        end

implement font_text_line_plan(f, parent, start, finish) = let
    val state = font_text_take(f)
    val result = line(f, state, parent, start, finish)
    val () = font_text_put(f, state)
in
    result
end
