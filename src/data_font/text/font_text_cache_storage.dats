#include "data_font/private/font_text_internal.hats"

(* The chain behind the head entry is indexed by its length: release and retain recurse on the
   structure, so no fuel is needed and a linear tail is never dropped. *)
fun release{n:nat} .<n>. (chain: FontTextChain(n)): void =
    case+ chain of
    | ~FontTextEnd() => ()
    | ~FontTextLink(key, layout, px, tail) => let
            val () = font_span_dispose(layout)
            val () = buf_free(key)
        in
            release(tail)
        end

implement font_text_chain_release(chain) = release(chain)

implement font_text_cache_release(slot) =
    case+ slot of
    | ~None_vt() => ()
    | ~Some_vt(cache) => let
            val+ ~FontTextCache(key, layout, px, tail) = cache
            val () = font_span_dispose(layout)
            val () = buf_free(key)
        in
            release(tail)
        end

implement font_text_cache_chain(slot) =
    case+ slot of
    | ~None_vt() => FontTextEnd()
    | ~Some_vt(cache) => let
            val+ ~FontTextCache(key, layout, px, tail) = cache
        in
            FontTextLink(key, layout, px, tail)
        end

implement font_text_cache_head(chain) =
    case+ chain of
    | ~FontTextEnd() => None_vt()
    | ~FontTextLink(key, layout, px, tail) => Some_vt(FontTextCache(key, layout, px, tail))

(* In place: keeps the first count entries that fit the byte budget, releases the rest. *)
fun retain{n:nat} .<n>. (
    left: int,
    chain: &FontTextChain(n) >> [m:nat] FontTextChain(m),
    budget: int
): void =
    case+ chain of
    | FontTextEnd() => ()
    | @FontTextLink(key, layout, px, tail) => let
            val size = buf_len(key)
        in
            if ile(left, 0) then let
                prval () = fold@(chain)
                val old = chain
                val () = chain := FontTextEnd()
            in
                release(old)
            end else if igt(size, budget) then let
                prval () = fold@(chain)
                val old = chain
                val () = chain := FontTextEnd()
            in
                release(old)
            end else let
                val () = retain(isub(left, 1), tail, isub(budget, size))
                prval () = fold@(chain)
            in
                ()
            end
        end

implement font_text_cache_retain(slot, count, budget) = let
    val first = font_text_cache_chain(slot)
    var chain = first
    val () = retain(count, chain, budget)
in
    chain
end
