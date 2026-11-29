#include "data_font/native/text/native_text_context_internal.hats"

fun after{k,i:nat | i < k}(
    bidi: !BidiDocumentOf(k),
    index: int(i),
    current: ArabicBoundary
): ArabicBoundary =
    if ige(iadd(index, 1), bidi_document_paragraph_end_at(bidi, index)) then
        BoundaryNone()
    else
        current

(* left scalars remain below the end: the slot left-1 is proven below n. *)
fun walk{k,m,n:nat | m < n; m <= k} .<m>. (
    left: int(m),
    map: !PropertyMap(3),
    text: !ScalarTextOf(k),
    bidi: !BidiDocumentOf(k),
    contexts: !NativeTextContextsOf(n),
    current: ArabicBoundary
): void =
    if left = 0 then
        ()
    else let
        val index = left - 1
        val next =
            native_context_next(map, scalar_value_at(text, index), after(bidi, index, current))
        val () = native_context_set_after(contexts, index, next)
    in
        walk(left - 1, map, text, bidi, contexts, next)
    end

implement native_context_after(map, text, bidi, contexts) = let
    val+ NativeTextContexts(before, after, n) = contexts
    val count = scalar_count(text)
in
    if count < n then let
        val () = walk(count, map, text, bidi, contexts, BoundaryNone())
    in
        true
    end else
        false
end

implement native_context_next(map, cp, current) = let
    val read = arabic_boundary_of(arabic_joining(map, cp))
in
    if read.found then read.boundary else current
end
