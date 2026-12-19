#include "data_font/native/text/native_text_items_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fn changed{n,i:nat | i < n}(
    a: !NativeTextAnalysisOf(n),
    index: int(i),
    level: int,
    script: ScriptCode
):<1> bool = let
    val next = native_text_analysis_script_at(a, index)
in
    ine(native_text_analysis_level(a, index), level) orelse ine(next.code, script.code)
end

(* A grapheme boundary at the paragraph end or where the level or script changes: index < n here. *)
fn boundary_at{n,i:nat | i < n}(
    a: !NativeTextAnalysisOf(n),
    index: int(i),
    paragraph: int,
    level: int,
    script: ScriptCode
):<1> bool =
    if native_text_analysis_grapheme_at(a, index) then (
        if ige(index, paragraph) then
            true
        else
            changed(a, index, level, script)
    ) else
        false

(* left scalars remain, so the scalar tested is n - left: the first boundary at or past it, or the end. *)
fun finish{n,k:nat | k <= n} .<k>. (
    left: int(k),
    a: !NativeTextAnalysisOf(n),
    limit: int(n),
    paragraph: int,
    level: int,
    script: ScriptCode
):<1> [r:int | n - k <= r; r <= n] int(r) =
    if left = 0 then
        limit
    else let
        val index = limit - left
    in
        if boundary_at(a, index, paragraph, level, script) then
            index
        else
            finish(left - 1, a, limit, paragraph, level, script)
    end

implement native_text_item_finish_at(a, start) = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
    val limit = scalar_count(text)
    val paragraph = bidi_document_paragraph_end_at(bidi, start)
    val level = native_text_analysis_level(a, start)
    val script = native_text_analysis_script_at(a, start)
in
    finish(limit - (start + 1), a, limit, paragraph, level, script)
end

(* The gate of the plain start: a start below 0 does not advance (the caller reports it); at or past the end the
   finish is the end. *)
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
    else
        native_text_item_finish_at(a, s)
end
