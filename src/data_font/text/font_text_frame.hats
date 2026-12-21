(* The frame every shaped text query shares: take the session, prepare the layout, run the body on it, put the
   cache and the session back. The body is the template font_text_frame$body, given for the result type, the
   renderer slot r and the extra values p of each query (FontTextNone when it has none); n is the source length. *)
extern fun{a,r,p:vt@ype} font_text_frame$body(
    f: !Font,
    cache: !FontTextCache,
    n: int,
    env: !r,
    extra: !p
): a
extern fun{a:vt@ype} font_text_frame$unready(): a
extern fun{a:vt@ype} font_text_frame$failed(error: FontSpanFailure): a

implement font_text_frame$unready<FontTextPixels> () = font_text_unready()

implement font_text_frame$failed<FontTextPixels> (error) = font_text_layout_error(error)

implement font_text_frame$unready<FontTextResultOf(1)> () = font_text_unready()

implement font_text_frame$failed<FontTextResultOf(1)> (error) = font_text_layout_error(error)

fun{a,r,p:vt@ype} font_text_cached{b:bool}(
    f: !Font,
    slot: !option_vt(FontTextCache, b),
    n: int,
    env: !r,
    extra: !p
):<1> a =
    case+ slot of
    | None_vt() => font_text_frame$failed<a>(SpanShaping())
    | Some_vt(cache) => font_text_frame$body<a,r,p>(f, cache, n, env, extra)

fun{a,r,p:vt@ype} font_text_shaped{k:int}(
    f: !Font,
    assets: !NativeTextAssets,
    held: &Option_vt(FontTextCache) >> _,
    primary: FaceId,
    fallback: FaceId,
    b: !Buf,
    n: int(k),
    env: !r,
    extra: !p
):<1> a = let
    val px = font_get_px(f)
    var cache: Option_vt(FontTextCache) = held
    val options: FontSpanOptions = @{
        primary = primary,
        fallback = fallback,
        scale = @{xPpem = px, yPpem = px}
    }
    val result = (
        case+ font_text_cache_prepare(cache, f, assets, b, n, options) of
        | ~Some_vt(error) => font_text_frame$failed<a>(error)
        | ~None_vt() => font_text_cached<a,r,p>(f, cache, n, env, extra)
    ): a
    val () = held := cache
in
    result
end

fun{a,r,p:vt@ype} font_text_session{b:bool}{k:int}(
    f: !Font,
    state: &option_vt(FontTextSession, b) >> option_vt(FontTextSession, b),
    source: !Buf,
    n: int(k),
    env: !r,
    extra: !p
):<1> a =
    case+ state of
    | @None_vt() => let
            prval () = fold@(state)
        in
            font_text_frame$unready<a>()
        end
    | @Some_vt(session) => let
            val+ @FontTextSession(assets, held, primary, fallback, metrics, spare) = session
            val result =
                font_text_shaped<a,r,p>(f, assets, held, primary, fallback, source, n, env, extra)
            prval () = fold@(session)
            prval () = fold@(state)
        in
            result
        end

(* The caller's plain length is read once, as a 32-bit int (as font_text_measure reads it). *)
fun{a,r,p:vt@ype} font_text_frame(f: !Font, b: !Buf, n: int, env: !r, extra: !p):<1> a = let
    var state = font_text_take(f)
    val k = int_of_llint(llint_of_any_int(n))
    val result = font_text_session<a,r,p>(f, state, b, k, env, extra)
    val () = font_text_put(f, state)
in
    result
end
