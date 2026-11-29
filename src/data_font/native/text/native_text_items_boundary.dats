#include "data_font/native/text/native_text_items_internal.hats"

fun changed{n,i:nat | i < n}(
    a: !NativeTextAnalysisOf(n),
    index: int(i),
    level: int,
    script: ScriptCode
): bool = let
    val next = native_text_analysis_script(a, index)
in
    ine(native_text_analysis_level(a, index), level) orelse ine(next.code, script.code)
end

(* A grapheme boundary at the paragraph end or where the level or script changes: index < n here. *)
fun boundary_at{n,i:nat | i < n}(
    a: !NativeTextAnalysisOf(n),
    index: int(i),
    paragraph: int,
    level: int,
    script: ScriptCode
): bool =
    if native_text_analysis_grapheme_at(a, index) then (
        if ige(index, paragraph) then
            true
        else
            changed(a, index, level, script)
    ) else
        false

fun finish{n,k,i:nat | i + k <= n} .<k>. (
    left: int(k),
    a: !NativeTextAnalysisOf(n),
    index: int(i),
    limit: int(n),
    paragraph: int,
    level: int,
    script: ScriptCode
): [r:int | i <= r; r <= n] int(r) =
    if left = 0 then
        limit
    else if boundary_at(a, index, paragraph, level, script) then
        index
    else
        finish(left - 1, a, index + 1, limit, paragraph, level, script)

(* A start below 0 does not advance (the caller reports it); at or past the end the finish is the end. *)
implement native_text_item_finish(a, start) = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
    val limit = scalar_count(text)
    val s = airlock_int(start)
in
    if s < 0 then let
        val () = println!("event=native_text_item_finish status=rejected reason=negative_start")
    in
        ~1
    end else if s >= limit then
        limit
    else let
        val paragraph = bidi_document_paragraph_end_at(bidi, s)
        val level = native_text_analysis_level(a, s)
        val script = native_text_analysis_script(a, s)
    in
        finish(limit - (s + 1), a, s + 1, limit, paragraph, level, script)
    end
end
