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

implement glyph_window_span_valid(span, limits, capacity) =
    glyph_window_status_valid(span.status)
        andalso ige(span.start, 0)
        andalso ile(span.start, limits.back)
        andalso ile(span.count, capacity)
        andalso ilt(span.start, span.count)
        andalso ige(span.input, 1)
        andalso ile(span.input, limits.input)
        andalso span.input <= span.count - span.start

(* A span that is not valid for the window has no input: the match answers a no-match. *)
fn window_count(span: GlyphWindowSpan, limits: OtContextLimits, capacity: int):<1> int =
    if glyph_window_span_valid(span, limits, capacity) then
        span.count
    else
        0

implement glyph_window_match_at(b, p, w, span) = let
    val+ GlyphContextWindow(glyphs, nodes, limits, capacity) = w
    val count = window_count(span, limits, capacity)
in
    ot_context_match_bounded_at(b, p, glyphs, count, span.start, span.input)
end

fn glyph_window_slot{c,a:nat}(nodes: !BufN(c), at: int(a)):<1> GlyphLinkId =
    if at < bufn_capacity(nodes) / 4 then let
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
    end else let
        val () = println!("event=glyph_window_node status=rejected reason=slot_beyond_capacity")
    in
        ~1
    end

implement glyph_window_node(w, span, sequence) = let
    val+ GlyphContextWindow(glyphs, nodes, limits, capacity) = w
in
    if not(glyph_window_span_valid(span, limits, capacity)) then
        ~1
    else if sequence < 0 then
        ~1
    else if sequence >= span.input then
        ~1
    else let
        val at = span.start + sequence
    in
        glyph_window_slot(nodes, at)
    end
end
