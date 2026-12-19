#include "data_font/native/text/native_text_context_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fn before{k,i:nat | i <= k}(
    bidi: !BidiDocumentOf(k),
    index: int(i),
    current: ArabicBoundary
):<1> ArabicBoundary =
    if index = 0 then
        BoundaryNone()
    else if ige(index, bidi_document_paragraph_end_at(bidi, index - 1)) then
        BoundaryNone()
    else
        current

(* left scalars remain after index, and index + left < n: every slot written is proven below n. *)
fun walk{k,m,n,i:nat | i + m < n; i + m <= k; n <= SZ_MAX} .<m>. (
    left: int(m),
    map: !PropertyMap(3),
    text: !ScalarTextOf(k),
    bidi: !BidiDocumentOf(k),
    contexts: !NativeTextContextsOf(n),
    index: int(i),
    current: ArabicBoundary
):<1> void = let
    val boundary = before(bidi, index, current)
    val () = native_context_set_before(contexts, index, boundary)
in
    if left = 0 then
        ()
    else let
        val next = native_context_next(map, scalar_value_at(text, index), boundary)
    in
        walk(left - 1, map, text, bidi, contexts, index + 1, next)
    end
end

(* The slot count is the scalar count + 1 (k < n), so every slot written is below n. *)
implement native_context_before(map, text, bidi, contexts) = let
    val+ NativeTextContexts(before, after, n) = contexts
in
    walk(scalar_count(text), map, text, bidi, contexts, 0, BoundaryNone())
end
