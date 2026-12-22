#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_work.sats"
staload "data_font/opentype/context/ot_context.sats"
staload "data_font/glyph/pass/glyph_pass_window.sats"

(* A span that is not valid for the window takes no slot: its count and input are 0. *)
implement glyph_window_span_taken(span, limits, capacity) = let
    val start = span.start
    and count = span.count
    and input = span.input
in
    if not(glyph_window_status_valid(span.status)) then
        @{start = 0, count = 0, input = 0}
    else if start > limits.back then
        @{start = 0, count = 0, input = 0}
    else if count > capacity then
        @{start = 0, count = 0, input = 0}
    else if start >= count then
        @{start = 0, count = 0, input = 0}
    else if input < 1 then
        @{start = 0, count = 0, input = 0}
    else if input > limits.input then
        @{start = 0, count = 0, input = 0}
    else if input > count - start then
        @{start = 0, count = 0, input = 0}
    else
        @{start = start, count = count, input = input}
end

(* A span that is not valid for the window has no input: the match answers a no-match. *)
implement glyph_window_match_at(b, p, w, span) = let
    val+ GlyphContextWindow(glyphs, nodes, limits, capacity) = w
    val taken = glyph_window_span_taken(span, limits, capacity)
in
    ot_context_match_bounded_at(b, p, glyphs, taken.count, taken.start, taken.input)
end

(* Input slot q of the span's p from start s on: s + q < s + p <= k, and the column holds the k slots. *)
fn input_slot{r,s,k,p:nat | r <= SZ_MAX; k <= r; s + p <= k}{q:int}(
    nodes: !arrayptr(Nat, r),
    taken: @{start = int(s), count = int(k), input = int(p)},
    sequence: int(q)
):<> GlyphLinkId =
    if sequence < 0 then
        ~1
    else if sequence >= taken.input then
        ~1
    else
        arrayptr_get_at<Nat>(nodes, g1int2uint_int_size(taken.start + sequence))

implement glyph_window_node(w, span, sequence) = let
    val+ GlyphContextWindow(glyphs, nodes, limits, capacity) = w
in
    input_slot(nodes, glyph_window_span_taken(span, limits, capacity), sequence)
end
