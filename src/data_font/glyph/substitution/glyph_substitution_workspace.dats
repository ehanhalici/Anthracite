#include "data_font/glyph/substitution/glyph_substitution_engine_internal.hats"
#include "mem_array.hats"

fn make(
    window: GlyphContextWindow,
    limits: OtContextLimits,
    c: GlyphSubstitutionCapacity
):<1> GlyphSubstitutionWorkspace = let
    val stack = glyph_substitution_stack_make(c.frames)
    and arena = glyph_context_arena_make(c.slots)
    val output = buf_make(64)
    val slots = c.input
    val glyphs = mem_array_make_elt<natLte(65535)>(i2sz(slots), 0)
    and nodes = bufn_make(4 * slots)
    and weights = mem_array_make_elt<GlyphComponents>(i2sz(slots), 0)
in
    GlyphSubstitutionWorkspace(window, stack, arena, output, glyphs, nodes, weights, slots, c.rows)
end

implement glyph_substitution_workspace_make(limits, capacity) =
    if not(glyph_substitution_ready(capacity.status)) then
        SubWorkspaceRejected(capacity.status)
    else
        case+ glyph_window_make(limits) of
        | ~WindowAllocated(window) => SubWorkspaceAccepted(make(window, limits, capacity))
        | ~WindowRejected(e) =>
            case+ e of
            | WindowCapacity() => SubWorkspaceRejected(GlyphPassCapacity())
            | WindowReference() => SubWorkspaceRejected(GlyphPassReference())
            | WindowDomain() => SubWorkspaceRejected(GlyphPassDomain())
            | WindowSkipped() => SubWorkspaceRejected(GlyphPassReference())
            | WindowReady() => SubWorkspaceRejected(GlyphPassReference())

implement glyph_substitution_workspace_dispose(w) = let
    val+ ~GlyphSubstitutionWorkspace(
        window,
        stack,
        arena,
        output,
        glyphs,
        nodes,
        weights,
        slots,
        maximum
    ) = w
    val () = glyph_window_dispose(window)
    and () = glyph_substitution_stack_dispose(stack)
    and () = glyph_context_arena_dispose(arena)
    val () = buf_free(output)
    and () = mem_array_free<natLte(65535)>(glyphs, i2sz(slots))
    and () = bufn_free(nodes)
in
    mem_array_free<GlyphComponents>(weights, i2sz(slots))
end

(* Every scratch row is rewritten before it is read (frames on push, ligature tables per match); the context
   arena and the output length are the only state a previous call leaves observable. *)
implement glyph_substitution_workspace_reset(w) = let
    val+ @GlyphSubstitutionWorkspace(
        window,
        stack,
        arena,
        output,
        glyphs,
        nodes,
        weights,
        slots,
        maximum
    ) = w
    val () = glyph_context_arena_reset(arena)
    val () = buf_clear(output)
    prval () = fold@(w)
in
    ()
end
