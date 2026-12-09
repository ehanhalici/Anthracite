(* Destination passing: each copied cell is linked before its tail is filled. *)
fun clone_pins_into{n:nat} .<n>. (pins: !EmbedPins(n), dst: &EmbedPins(n)? >> EmbedPins(n)): void =
    case+ pins of
    | EmbedPinsNil() => dst := EmbedPinsNil()
    | EmbedPinsCons(path, stamp, key, rest) => let
            val () = dst := EmbedPinsCons{0}(view_path_copy(path), stamp, key, _)
            val+ EmbedPinsCons(_, _, _, tail) = dst
            val () = clone_pins_into(rest, tail)
            prval () = fold@(dst)
        in
            ()
        end

fun clone_work_pins{n:nat}(pins: !EmbedPins(n)): EmbedPins(n) = let
    var copy: EmbedPins(n)?
    val () = clone_pins_into(pins, copy)
in
    copy
end

fun find_work_pins{n:nat} .<n>. (cache: !CacheList(n)): EmbedPinsAll =
    case+ cache of
    | CNil() => EmbedPinsNil()
    | CWork(state, pins, rest) => clone_work_pins(pins)
    | CCons(p, t, w, h, rest) => find_work_pins(rest)
    | CEmbed(p, s, d, w, h, rest) => find_work_pins(rest)
    | CSelection(s, p, rest) => find_work_pins(rest)
    | CMemo(m, rest) => find_work_pins(rest)
    | CView(p, s, state, rest) => find_work_pins(rest)

implement work_clone_pins(cache) = find_work_pins(cache)

fun promote_visible_view(
    cache: &Cache >> _,
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
): void = let
    val geometry = cache_view_take_at(cache, path, stamp, key)
in
    case+ geometry of
    | ~None_vt() => ()
    | ~Some_vt(snapshot) =>
        cache := CView(view_path_copy(path), stamp, EmbedViewReady(key, snapshot), cache)
end

fun promote_visible_document(cache: &Cache >> _, path: !Buf, stamp: EmbedSourceStamp): void = let
    val doc = cache_take_embed(cache, path, stamp)
in
    case+ doc of
    | ~None_vt() => ()
    | ~Some_vt(child) => cache := CEmbed(view_path_copy(path), stamp, child, 0, 0, cache)
end

(* What a visible pin keeps in the cache: its laid-out view or its document. *)
datatype PinPromotion =
      PromoteView
    | PromoteDocument

fun promote_pin(
    cache: &Cache >> _,
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey,
    what: PinPromotion
): void =
    if not(embedded_source_equal(stamp, memo_stamp(cache, path))) then
        ()
    else (
        case+ what of
        | PromoteView() => promote_visible_view(cache, path, stamp, key)
        | PromoteDocument() => promote_visible_document(cache, path, stamp)
    )

fun promote_pins{n:nat} .<n>. (cache: &Cache >> _, pins: EmbedPins(n), what: PinPromotion): void =
    case+ pins of
    | ~EmbedPinsNil() => ()
    | ~EmbedPinsCons(path, stamp, key, rest) => let
            val () = promote_pin(cache, path, stamp, key, what)
            val () = buf_free(path)
        in
            promote_pins(cache, rest, what)
        end

implement work_promote_views(cache) = let
    val pins = work_clone_pins(cache)
in
    promote_pins(cache, pins, PromoteView())
end

implement work_promote_documents(cache) = let
    val pins = work_clone_pins(cache)
in
    promote_pins(cache, pins, PromoteDocument())
end
