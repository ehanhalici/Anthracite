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

(* The slot lies among the window's slots: its word fits the column (4*a + 4 <= c). *)
fn glyph_window_slot{c,a:nat | 4 * a + 4 <= c}(nodes: !BufN(c), at: int(a)):<1> GlyphLinkId = let
    val id = bufn_get32(nodes, at)
in
    (* Columns are written only by glyph_window_write with a stored node id (>= 0); the guard is a logged fallback. *)
    if id >= ~1 then
        id
    else let
        val () = println!("event=glyph_window_node status=rejected reason=invalid_node_id")
    in
        ~1
    end
end

(* Input slot q of the span's p from start s on: s + q < s + p <= k, and the k slots fit the column. *)
fn input_slot{c,k,s,p:nat | 4 * k <= c; c <= SZ_MAX; s + p <= k}{q:int}(
    nodes: !BufN(c),
    taken: @{start = int(s), count = int(k), input = int(p)},
    sequence: int(q)
):<1> GlyphLinkId =
    if sequence < 0 then
        ~1
    else if sequence >= taken.input then
        ~1
    else
        glyph_window_slot(nodes, taken.start + sequence)

implement glyph_window_node(w, span, sequence) = let
    val+ GlyphContextWindow(glyphs, nodes, limits, capacity) = w
in
    input_slot(nodes, glyph_window_span_taken(span, limits, capacity), sequence)
end
