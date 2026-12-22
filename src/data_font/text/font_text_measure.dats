#include "data_font/private/font_text_internal.hats"
#include "data_font/text/font_text_pixels.hats"
#include "foundation/arith_strict.hats"
staload "core_runtime/performance.sats"
staload "data_font/text/private/font_text_dispatch.sats"
staload "data_font/resources/face_id.sats"

(* The width of the prepared layout in pixels; it is recorded in the metrics table as it is answered, so only a ready
   width is ever recorded (a failed layout answers its error and records nothing). *)
fn measured{b:bool}{n:int}(
    slot: !option_vt(FontTextCache, b),
    metrics: &FontTextMetrics >> FontTextMetrics,
    f: !Font,
    source: !Buf,
    length: int(n),
    px: FontPx
):<1> FontTextPixels =
    case+ slot of
    | None_vt() => font_text_layout_error(SpanShaping())
    | Some_vt(cache) => let
            val+ FontTextCache(key, layout, size, tail) = cache
            val width = pixels(font_span_width(layout))
            val () = font_text_metrics_insert_width(metrics, f, source, length, px, width)
        in
            font_text_valued(width)
        end

fn miss{n:int}(
    f: !Font,
    assets: !NativeTextAssets,
    cache: &Option_vt(FontTextCache) >> _,
    metrics: &FontTextMetrics >> FontTextMetrics,
    b: !Buf,
    length: int(n),
    options: FontSpanOptions
):<1> FontTextPixels =
    case+ font_text_cache_prepare(cache, f, assets, b, length, options) of
    | ~Some_vt(error) => font_text_layout_error(error)
    | ~None_vt() => measured(cache, metrics, f, b, length, options.scale.yPpem)

fn width_with{n:int}(
    f: !Font,
    assets: !NativeTextAssets,
    held: &Option_vt(FontTextCache) >> _,
    primary: FaceId,
    fallback: FaceId,
    metrics: &FontTextMetrics >> FontTextMetrics,
    b: !Buf,
    length: int(n)
):<1> FontTextPixels = let
    val px = font_get_px(f)
    var cache: Option_vt(FontTextCache) = held
    val options: FontSpanOptions = @{
        primary = primary,
        fallback = fallback,
        scale = @{xPpem = px, yPpem = px}
    }
    val known = font_text_metrics_lookup(metrics, f, b, length, px)
    val result = (
        if known.found then
            font_text_valued(known.value)
        else
            miss(f, assets, cache, metrics, b, length, options)
    ): FontTextPixels
    val () = held := cache
in
    result
end

(* The session is read in place (no unbox and rebox per query). The caller's plain length is read once
   as a 32-bit int; the metrics table and the layout cache compare it with the buffer. *)
fn active(
    f: !Font,
    session: &FontTextSession >> FontTextSession,
    b: !Buf,
    length: int
):<1> FontTextPixels = let
    val+ @FontTextSession(assets, held, primary, fallback, metrics, spare) = session
    val n = int_of_llint(llint_of_any_int(length))
    val result = width_with(f, assets, held, primary, fallback, metrics, b, n)
    prval () = fold@(session)
in
    result
end

(* Raw text is copied into the session's spare buffer (no buffer per call). *)
fn raw_active{n:nat}(
    f: !Font,
    session: &FontTextSession >> FontTextSession,
    p: ptr,
    length: int(n)
):<1> FontTextPixels = let
    val+ @FontTextSession(assets, held, primary, fallback, metrics, spare) = session
    val () = buf_clear(spare)
    val () = buf_append(spare, p, length)
    val result = width_with(f, assets, held, primary, fallback, metrics, spare, length)
    prval () = fold@(session)
in
    result
end

fn raw_width{n:nat}(
    f: !Font,
    state: &Option_vt(FontTextSession) >> _,
    p: ptr,
    length: int(n)
):<1> FontTextPixels =
    case+ state of
    | @None_vt() => let
            prval () = fold@(state)
        in
            font_text_unready()
        end
    | @Some_vt(session) => let
            val result = raw_active(f, session, p, length)
            prval () = fold@(state)
        in
            result
        end

implement font_text_width_raw(f, p, length) = let
    var state = font_text_take(f)
    val () = performance_note(PERF_WIDTH_QUERIES, 1)
    val result = raw_width(f, state, p, length)
    val () = font_text_put(f, state)
in
    result
end

fn session_width(
    f: !Font,
    state: &Option_vt(FontTextSession) >> _,
    b: !Buf,
    length: int
):<1> FontTextPixels =
    case+ state of
    | @None_vt() => let
            prval () = fold@(state)
        in
            font_text_unready()
        end
    | @Some_vt(session) => let
            val result = active(f, session, b, length)
            prval () = fold@(state)
        in
            result
        end

implement font_text_width(f, b, length) = let
    var state = font_text_take(f)
    val () = performance_note(PERF_WIDTH_QUERIES, 1)
    val result = session_width(f, state, b, length)
    val () = font_text_put(f, state)
in
    result
end
