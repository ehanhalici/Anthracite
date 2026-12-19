#include "data_font/private/font_text_internal.hats"
#include "foundation/arith_strict.hats"

(* The chain behind the head entry is indexed by its length: release and retain recurse on the
   structure, so no fuel is needed and a linear tail is never dropped. *)
fun release{n:nat} .<n>. (chain: FontTextChain(n)):<1> void =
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

(* In place: keeps the first count entries that fit the byte budget, releases the rest. The count is a natural that
   counts down to 0; an entry larger than what is left of the budget ends the chain, so the budget that is subtracted
   from is at least the entry's size (a natural), which fits. *)
fun retain{n,c:nat}{k:int} .<n>. (
    left: int(c),
    chain: &FontTextChain(n) >> [m:nat] FontTextChain(m),
    budget: int(k)
):<1> void =
    case+ chain of
    | FontTextEnd() => ()
    | @FontTextLink(key, layout, px, tail) => let
            val size = buf_len(key)
        in
            if left = 0 then let
                prval () = fold@(chain)
                val old = chain
                val () = chain := FontTextEnd()
            in
                release(old)
            end else if size > budget then let
                prval () = fold@(chain)
                val old = chain
                val () = chain := FontTextEnd()
            in
                release(old)
            end else let
                val () = retain(left - 1, tail, budget - size)
                prval () = fold@(chain)
            in
                ()
            end
        end

implement font_text_cache_retain_sized(slot, count, budget) = let
    val first = font_text_cache_chain(slot)
    var chain = first
    val () = retain(count, chain, budget)
in
    chain
end
