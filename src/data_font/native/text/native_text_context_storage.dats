#include "data_font/native/text/native_text_context_internal.hats"
staload "mem.sats"
#include "mem_array.hats"

(* One boundary slot per scalar plus the end of text: the slot count is the scalar count + 1. *)
fun filled{n:pos}(
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    contexts: !NativeTextContextsOf(n)
): bool = let
    val+ NativeTextAssets(aux, words, lines, east) = assets
    val+ NativeTextAux(base, s, b, br, mirrors) = aux
    val+ NativeTextBase(shape, norm, mcm) = base
    val+ NativeShapeData(db, c, i, j) = shape
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
    val first = native_context_before(j, text, bidi, contexts)
in
    if first then
        native_context_after(j, text, bidi, contexts)
    else
        false
end

fun allocated(
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    count: int
): NativeContextRead = let
    val n = airlock_pos(iadd(count, 1))
    val contexts = NativeTextContexts(
        mem_array_make_elt<ArabicBoundary>(i2sz(n), BoundaryNone()),
        mem_array_make_elt<ArabicBoundary>(i2sz(n), BoundaryNone()),
        n
    )
in
    if filled(assets, a, contexts) then
        NativeContextAccepted(contexts)
    else let
        val () = native_text_context_dispose(contexts)
    in
        NativeContextRejected(ContextCapacity())
    end
end

implement native_text_context_make(assets, a) = allocated(assets, a, native_text_analysis_count(a))

implement native_context_set_before(contexts, index, value) = let
    val+ NativeTextContexts(before, after, n) = contexts
in
    arrayptr_set_at<ArabicBoundary>(before, i2sz(index), value)
end

implement native_context_set_after(contexts, index, value) = let
    val+ NativeTextContexts(before, after, n) = contexts
in
    arrayptr_set_at<ArabicBoundary>(after, i2sz(index), value)
end

(* Both slots are parsed once against the slot count; a slot outside it is None, never a default boundary. *)
fun slots{n:pos}(
    before: !arrayptr(ArabicBoundary, n),
    after: !arrayptr(ArabicBoundary, n),
    n: int(n),
    start: int,
    finish: int
): Option_vt(ArabicContext) = let
    val s = airlock_int(start)
    val e = airlock_int(finish)
in
    if s >= 0 then (
        if s < n then (
            if e >= 0 then (
                if e < n then
                    Some_vt(@{
                        before = arrayptr_get_at<ArabicBoundary>(before, i2sz(s)),
                        after = arrayptr_get_at<ArabicBoundary>(after, i2sz(e))
                    })
                else
                    None_vt()
            ) else
                None_vt()
        ) else
            None_vt()
    ) else
        None_vt()
end

implement native_text_context_at(contexts, start, finish) = let
    val+ NativeTextContexts(before, after, n) = contexts
in
    slots(before, after, n, start, finish)
end

implement native_text_context_dispose(contexts) = let
    val+ ~NativeTextContexts(before, after, n) = contexts
in
    mem_array_free(before, i2sz(n));
    mem_array_free(after, i2sz(n))
end
