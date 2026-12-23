#include "font/glyph/core/glyph_reverse_test.hats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"
staload "data_font/glyph/pass/glyph_pass_window.sats"
staload "data_font/glyph/context/glyph_context_arena_types.sats"
staload "data_font/glyph/context/glyph_context_arena.sats"
staload "data_font/glyph/context/glyph_context_arena_work.sats"
staload "font/glyph/core/glyph_window_contracts.sats"
staload "font/glyph/context/glyph_context_arena_contracts.sats"

(* The proof gate of the arena: a count outside the window's input run and a position past the chain are
   refused here, before the calls whose types exclude them. *)
fun glyph_context_arena_capture_t(
    arena: &GlyphContextArena >> GlyphContextArena,
    w: !GlyphContextWindow,
    span: GlyphWindowSpan,
    count: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
): GlyphContextChainRead =
    if count < 1 then let
        val () = println!("event=glyph_context_capture status=rejected reason=count_below_one")
    in
        @{status = GlyphPassReference(), chain = glyph_context_chain_empty()}
    end else if count > span.input then let
        val () = println!("event=glyph_context_capture status=rejected reason=count_above_input")
    in
        @{status = GlyphPassReference(), chain = glyph_context_chain_empty()}
    end else
        glyph_context_arena_capture(arena, w, span, count, remaining)

fun glyph_context_arena_node_t(
    arena: !GlyphContextArena,
    chain: GlyphContextChain,
    index: Nat,
    remaining: &WorkLeft >> WorkLeft
): GlyphContextNode =
    if index >= chain.count then let
        val () = println!("event=glyph_context_node status=rejected reason=index_past_chain")
    in
        @{status = GlyphPassReference(), node = ~1}
    end else
        glyph_context_arena_node(arena, chain, index, remaining)
