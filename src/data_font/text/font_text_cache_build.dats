#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"

(* The first length bytes of b, as an owned key. *)
fn key_of{c,n:nat | n <= c}(b: !BufN(c), length: int(n)):<1> Buf = let
    var key: Buf = buf_make(length)
    val () = buf_append_range(key, b, 0, length)
in
    key
end

(* The key is copied while the source is indexed, before the layout is made: the copy proves its range by the
   one capacity test (a length past the capacity is refused here, before any shaping); a rejected layout frees it. *)
fn fresh{n:nat}(
    slot: &Option_vt(FontTextCache) >> Option_vt(FontTextCache),
    f: !Font,
    assets: !NativeTextAssets,
    b: !Buf,
    length: int(n),
    options: FontSpanOptions
):<1> Option_vt(FontSpanFailure) = let
    val () = buf_index_borrow(b)
in
    if length <= bufn_capacity(b) then let
        val key = key_of(b, length)
        val () = buf_unindex_borrow(b)
    in
        case+ font_span_make(f, assets, b, length, options) of
        | ~FontSpanRejected(error) => let
                val () = buf_free(key)
            in
                Some_vt(error)
            end
        | ~FontSpanAccepted(layout) => let
                val old = slot
                val tail = font_text_cache_retain_sized(old, 127, 262144 - length)
                val () = slot := Some_vt(FontTextCache(key, layout, options.scale.yPpem, tail))
            in
                None_vt()
            end
    end else let
        val () = buf_unindex_borrow(b)
    in
        Some_vt(SpanAnalysis())
    end
end

(* Most recent first without boxes: the matching link box is unlinked, its entry swapped
   with the head entry, and the box (now holding the old head) relinked in front of the chain. *)
fn promote{n:nat}(
    chain: &FontTextChain(n) >> [m:nat] FontTextChain(m),
    key: &Buf >> Buf,
    layout: &FontSpanLayout >> FontSpanLayout,
    size: &FontPx >> FontPx,
    f: !Font,
    b: !Buf,
    length: int,
    px: FontPx
):<1> bool = let
    val node = font_text_chain_unlink(chain, f, b, length, px)
in
    case+ node of
    | ~FontTextEnd() => false
    | @FontTextLink(k, l, p, t) => let
            val held_key = k
            val () = k := key
            val () = key := held_key
            val held_layout = l
            val () = l := layout
            val () = layout := held_layout
            val held_size = p
            val () = p := size
            val () = size := held_size
            val emptied = t
            val () = font_text_chain_release(emptied)
            val rest = chain
            val () = t := rest
            prval () = fold@(node)
            val () = chain := node
        in
            true
        end
end

fn selected{n:nat}(
    slot: &Option_vt(FontTextCache) >> Option_vt(FontTextCache),
    f: !Font,
    assets: !NativeTextAssets,
    b: !Buf,
    length: int(n),
    options: FontSpanOptions
):<1> Option_vt(FontSpanFailure) =
    case+ slot of
    | @None_vt() => let
            prval () = fold@(slot)
        in
            fresh(slot, f, assets, b, length, options)
        end
    | @Some_vt(cache) => let
            val+ @FontTextCache(key, layout, size, chain) = cache
            var k: Buf = key
            var l: FontSpanLayout = layout
            var p: FontPx = size
            var c: FontTextChainAny = chain
            val hit = promote(c, k, l, p, f, b, length, options.scale.yPpem)
            val () = key := k
            val () = layout := l
            val () = size := p
            val () = chain := c
            prval () = fold@(cache)
            prval () = fold@(slot)
        in
            if hit then
                None_vt()
            else
                fresh(slot, f, assets, b, length, options)
        end

fn head{a:bool}(
    slot: !option_vt(FontTextCache, a),
    f: !Font,
    b: !Buf,
    length: int,
    px: FontPx
):<1> bool =
    case+ slot of
    | None_vt() => false
    | Some_vt(cache) => font_text_cache_matches(cache, f, b, length, px)

(* The length is indexed: a negative one is refused, and one past the buffer's capacity is refused by fresh before
   any shaping (no cached key can match it: a key matches only bytes inside the buffer's length). *)
implement font_text_cache_prepare(slot, f, assets, b, length, options) =
    if length < 0 then
        Some_vt(SpanAnalysis())
    else if head(slot, f, b, length, options.scale.yPpem) then
        None_vt()
    else
        selected(slot, f, assets, b, length, options)
