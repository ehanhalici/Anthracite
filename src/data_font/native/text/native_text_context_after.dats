#include "data_font/native/text/native_text_context_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fn after{k,i:nat | i < k; i < SZ_MAX}(
    bidi: !BidiDocumentOf(k),
    index: int(i),
    current: ArabicBoundary
):<1> ArabicBoundary =
    if ige(index + 1, bidi_document_paragraph_end_at(bidi, index)) then
        BoundaryNone()
    else
        current

(* left scalars remain below the end: the slot left-1 is proven below n. *)
fun walk{k,m,n:nat | m < n; m <= k; n <= SZ_MAX} .<m>. (
    left: int(m),
    map: !PropertyMap(3),
    text: !ScalarTextOf(k),
    bidi: !BidiDocumentOf(k),
    contexts: !NativeTextContextsOf(n),
    current: ArabicBoundary
):<1> void =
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

(* The slot count is the scalar count + 1 (k < n), so every slot written is below n. *)
implement native_context_after(map, text, bidi, contexts) = let
    val+ NativeTextContexts(before, after, n) = contexts
in
    walk(scalar_count(text), map, text, bidi, contexts, BoundaryNone())
end

implement native_context_next(map, cp, current) =
    arabic_boundary_next(arabic_joining(map, cp), current)
