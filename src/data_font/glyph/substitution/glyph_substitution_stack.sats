staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_stack_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_lookup_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/context/glyph_context_arena_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"

fun glyph_substitution_frame_enter(
    lookup: natLte(65535),
    node: GlyphLinkId,
    generation: Sz
):<> GlyphSubstitutionFrame
fun glyph_substitution_frame_empty():<> GlyphSubstitutionFrame
fun glyph_substitution_frame_missing():<> GlyphSubstitutionFrame
(* False for the state of the frame answered for a depth outside the stack. *)
fun glyph_substitution_frame_present(state: GlyphSubstitutionFrameState):<> bool
fun glyph_substitution_frame_nested(
    old: GlyphSubstitutionFrame,
    step: GlyphSubstitutionStep
):<> GlyphSubstitutionFrame
(* The frame after its action at index, the cursor's own value: the cursor moves to index + 1. *)
fun glyph_substitution_frame_action{i:nat | i < 65535}(
    old: GlyphSubstitutionFrame,
    index: int(i)
):<> GlyphSubstitutionFrame
fun glyph_substitution_frame_chain(
    old: GlyphSubstitutionFrame,
    chain: GlyphContextChain
):<> GlyphSubstitutionFrame
fun glyph_substitution_stack_make(maximum: Nat):<1> GlyphSubstitutionStack
fun glyph_substitution_stack_dispose(stack: GlyphSubstitutionStack):<1> void

(* A depth outside the stack is reported: get answers the SubstitutionMissing frame and set false; nothing is
   read or written then. *)
fun glyph_substitution_stack_get(
    stack: !GlyphSubstitutionStack,
    index: Nat
):<> GlyphSubstitutionFrame
fun glyph_substitution_stack_set(
    stack: !GlyphSubstitutionStack,
    index: Nat,
    frame: GlyphSubstitutionFrame
):<!wrt> bool
fun glyph_substitution_stack_reserve(
    stack: &GlyphSubstitutionStack >> GlyphSubstitutionStack,
    needed: Nat
):<1> GlyphPassStatus
(* A repeated active key is a no-progress recursive cycle. A real GSUB edit
   changes generation, allowing a recursive lookup to examine its new text. The depth is the
   engine's own frame index, a natural by its type. *)
fun glyph_substitution_stack_cycle(
    stack: !GlyphSubstitutionStack,
    depth: Sz,
    lookup: natLte(65535),
    node: GlyphLinkId,
    generation: Sz,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPassStatus
fun glyph_substitution_stack_rebase(
    stack: !GlyphSubstitutionStack,
    depth: Sz,
    arena: &GlyphContextArena >> GlyphContextArena,
    run: !GlyphRun(1),
    insertion: GlyphContextInsertion,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPassStatus
