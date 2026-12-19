(* Destination passing: each copied cell is linked before its tail is filled. *)
fun clone_pins_into{n:nat} .<n>. (
    pins: !EmbedPins(n),
    dst: &EmbedPins(n)? >> EmbedPins(n)
):<1> void =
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

fn clone_work_pins{n:nat}(pins: !EmbedPins(n)):<1> EmbedPins(n) = let
    var copy: EmbedPins(n)?
    val () = clone_pins_into(pins, copy)
in
    copy
end

fn find_work_pins{n:nat}(list: !WorkList(n)):<1> EmbedPinsAll =
    case+ list of
    | WorkNil() => EmbedPinsNil()
    | WorkCons(state, pins, rest) => clone_work_pins(pins)

implement work_clone_pins(cache) = find_work_pins(cache.work)

fn promote_visible_view(
    cache: &Cache >> _,
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
):<1> void = views_promote(cache.views, path, stamp, key)

fn promote_visible_document(cache: &Cache >> _, path: !Buf, stamp: EmbedSourceStamp):<1> void = let
    val doc = cache_take_embed(cache, path, stamp)
in
    case+ doc of
    | ~None_vt() => ()
    | ~Some_vt(child) =>
        cache.embeds := EmbedCons(view_path_copy(path), stamp, child, 0, 0, cache.embeds)
end

(* What a visible pin keeps in the cache: its laid-out view or its document. *)
datatype PinPromotion =
      PromoteView
    | PromoteDocument

fn promote_pin(
    cache: &Cache >> _,
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey,
    what: PinPromotion
):<1> void =
    if not(embedded_source_equal(stamp, memo_stamp(cache, path))) then
        ()
    else
        case+ what of
        | PromoteView() => promote_visible_view(cache, path, stamp, key)
        | PromoteDocument() => promote_visible_document(cache, path, stamp)

fun promote_pins{n:nat} .<n>. (
    cache: &Cache >> _,
    pins: EmbedPins(n),
    what: PinPromotion
):<1> void =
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
