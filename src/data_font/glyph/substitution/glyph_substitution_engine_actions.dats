#include "data_font/glyph/substitution/glyph_substitution_engine_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/context/ot_context.sats"

(* clamp: a stack of SZ_MAX frames cannot be held in memory; the depth stops there *)
fn deeper(depth: Sz):<> Sz = if depth < SZ_MAX_VALUE then depth + 1 else depth

fn pushed{i:nat | i < 65535}(
    stack: &GlyphSubstitutionStack >> GlyphSubstitutionStack,
    frame: GlyphSubstitutionFrame,
    index: int(i),
    depth: Sz,
    lookup: natLte(65535),
    node: GlyphLinkId,
    generation: Sz
):<!wrt> GlyphSubstitutionEvent =
    if not(glyph_substitution_stack_set(
        stack,
        depth,
        glyph_substitution_frame_action(frame, index)
    ))
    then
        glyph_substitution_event_fault(GlyphPassReference())
    else let
        val next = deeper(depth)
    in
        if glyph_substitution_stack_set(
            stack,
            next,
            glyph_substitution_frame_enter(lookup, node, generation)
        )
        then
            glyph_substitution_event_continue(next)
        else
            glyph_substitution_event_fault(GlyphPassReference())
    end

fn push{i:nat | i < 65535}(
    stack: &GlyphSubstitutionStack >> GlyphSubstitutionStack,
    frame: GlyphSubstitutionFrame,
    index: int(i),
    depth: Sz,
    lookup: natLte(65535),
    node: GlyphLinkId,
    generation: Sz
):<1> GlyphSubstitutionEvent = let
    val status = glyph_substitution_stack_reserve(stack, depth + 2)
in
    if not(glyph_pass_ready(status)) then
        glyph_substitution_event_fault(status)
    else
        pushed(stack, frame, index, depth, lookup, node, generation)
end

fn action{nb:nat}{n,i:nat | i < n}(
    b: !BufN(nb),
    frame: GlyphSubstitutionFrame,
    context: OtContextMatchOf(1, n),
    index: int(i),
    stack: &GlyphSubstitutionStack >> GlyphSubstitutionStack,
    arena: !GlyphContextArena,
    depth: Sz,
    generation: Sz,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionEvent = let
    val chain = frame.chain
in
    case+ ot_context_action_n(b, context, index) of
    | ~ContextActionOutside() => glyph_substitution_event_fault(GlyphPassContextAction())
    | ~ContextActionFound(lookup) => let
            val position = lookup.position
        in
            if position >= chain.count then (
                if glyph_substitution_stack_set(
                    stack,
                    depth,
                    glyph_substitution_frame_action(frame, index)
                )
                then
                    glyph_substitution_event_continue(depth)
                else
                    glyph_substitution_event_fault(GlyphPassReference())
            ) else let
                val target = glyph_context_arena_node(arena, chain, position, remaining)
            in
                if glyph_pass_ready(target.status) then
                    push(stack, frame, index, depth, lookup.lookup, target.node, generation)
                else
                    glyph_substitution_event_fault(target.status)
            end
        end
end

fn advance(
    run: !GlyphRun(1),
    frame: GlyphSubstitutionFrame,
    depth: Sz,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionEvent = let
    val next = glyph_substitution_next(run, frame.next, remaining)
in
    if glyph_pass_ready(next.status) then
        glyph_substitution_event_done(depth, next.node, frame.matched)
    else
        glyph_substitution_event_fault(next.status)
end

(* The frame's action cursor against the opened match's action count: a spent cursor advances. *)
fn stepped{nb:nat}(
    b: !BufN(nb),
    run: !GlyphRun(1),
    frame: GlyphSubstitutionFrame,
    stack: &GlyphSubstitutionStack >> GlyphSubstitutionStack,
    arena: &GlyphContextArena >> GlyphContextArena,
    depth: Sz,
    generation: Sz,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionEvent = let
    val context = frame.context
    and index = frame.action
in
    if index < context.actionCount then
        action(b, frame, context, index, stack, arena, depth, generation, remaining)
    else
        advance(run, frame, depth, remaining)
end

implement glyph_substitution_actions(b, run, w, depth, generation, remaining) = let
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
    val frame = glyph_substitution_stack_get(stack, depth)
    val event =
        case+ frame.state of
        | SubstitutionMissing() => glyph_substitution_event_fault(GlyphPassReference())
        | SubstitutionEnter() => stepped(b, run, frame, stack, arena, depth, generation, remaining)
        | SubstitutionActions() =>
            stepped(b, run, frame, stack, arena, depth, generation, remaining)
    prval () = fold@(w)
in
    event
end
