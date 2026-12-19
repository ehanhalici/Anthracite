#include "data_font/private/native_text_analysis_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

implement native_text_analysis_count(a) = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
in
    scalar_count(text)
end

implement native_text_analysis_level(a, index) = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
in
    bidi_document_level_at(bidi, index)
end

implement native_text_analysis_script(a, index) = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
in
    script_items_code_at(scripts, index)
end

implement native_text_analysis_script_at(a, index) = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
in
    script_items_code_at(scripts, index)
end

implement native_text_analysis_grapheme_at(a, index) = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
in
    ine(bufn_get(graphemes, index), 0)
end

implement native_text_analysis_grapheme_opt(a, index) = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
    val k = airlock_int(index)
    val count = scalar_count(text)
in
    if k < 0 then
        @(false, false)
    else if k > count then
        @(false, false)
    else
        @(true, ine(bufn_get(graphemes, k), 0))
end

implement native_text_analysis_break(a, index) = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
in
    line_break_at(breaks, index)
end

implement native_text_analysis_dispose(a) = let
    val+ ~NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
    val () = scalar_dispose(text)
    and () = bidi_document_dispose(bidi)
    and () = script_items_dispose(scripts)
    val () = line_breaks_dispose(breaks)
in
    bufn_free(graphemes)
end
