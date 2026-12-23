#include "data_font/glyph/substitution/glyph_substitution_lookup_internal.hats"
staload "data_font/opentype/context/ot_context_slots.sats"
staload "data_font/opentype/context/ot_context.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_work.sats"
staload "data_font/glyph/pass/glyph_pass_reverse_work.sats"

fun matched{x:nat | x <= SZ_MAX}(
    run: !GlyphRun(1),
    w: !GlyphContextWindow,
    span: GlyphWindowSpanOf(x),
    result: OtContextMatchIn(1, x),
    arena: &GlyphContextArena >> GlyphContextArena,
    next: GlyphLinkId,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionStep =
    case+ result.outcome of
    | ContextMissed() => glyph_substitution_unchanged(next)
    | ContextSetOutside() => glyph_substitution_fault(GlyphPassContextSet())
    | ContextRuleOutside() => glyph_substitution_fault(GlyphPassContextRule())
    | ContextMatched() => let
            val last = glyph_window_node(w, span, result.inputCount - 1)
            val row = glyph_run_query(run, last)
            val chain = glyph_context_arena_capture(arena, w, span, result.inputCount, remaining)
        in
            if not(last = ~1) then
                @{
                    kind = SubstitutionNested(),
                    status = chain.status,
                    next = row.links.next,
                    matched = true,
                    context = result,
                    chain = chain.chain,
                    insertion = @{node = ~1, first = 0, added = 0}
                }
            else
                glyph_substitution_fault(GlyphPassReference())
        end

fn windowed{nb,im:nat | im <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    program: !OtContextProgramOf(1, im),
    limits: OtContextLimits,
    m: !GlyphMetadataOf(gm),
    run: !GlyphRun(1),
    h: OtLookupInfo(1),
    o: GlyphSubstitutionOptions,
    node: GlyphLinkId,
    w: !GlyphContextWindow,
    arena: &GlyphContextArena >> GlyphContextArena,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionStep = let
    val+ GlyphRun(phase, meta0, s) = run
    var meta: GlyphRunMeta = meta0
in
    case+ glyph_storage_node(s, node) of
    | @{found = false, at = _} => glyph_substitution_fault(GlyphPassReference())
    | @{found = true, at = at} => let
            val links = glyph_storage_links(s, at)
            val span = glyph_window_gather_limits(
                b,
                m,
                s,
                meta,
                @{flags = h.flags, set = h.markSet, selection = o.selection},
                at,
                w,
                limits,
                remaining
            )
        in
            case+ span.status of
            | WindowReady() => matched(
                    run,
                    w,
                    span,
                    glyph_window_match_at(b, program, w, span),
                    arena,
                    links.next,
                    remaining
                )
            | WindowSkipped() => glyph_substitution_unchanged(links.next)
            | WindowDomain() => glyph_substitution_fault(GlyphPassDomain())
            | WindowReference() => glyph_substitution_fault(GlyphPassReference())
            | WindowCapacity() => glyph_substitution_fault(GlyphPassCapacity())
        end
end

(* The window opens at the current glyph, which glyph_substitution_step already passed through the
   lookup flags and mark filter. A glyph outside the subtable's first coverage makes every window a
   no-match, so it is answered before the window is gathered; a missing node keeps the gathered path. *)
fn query{nb,im:nat | im <= nb}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    p: !OtContextSlotOf(1, im),
    m: !GlyphMetadataOf(gm),
    run: !GlyphRun(1),
    h: OtLookupInfo(1),
    o: GlyphSubstitutionOptions,
    node: GlyphLinkId,
    current: GlyphView,
    w: !GlyphContextWindow,
    arena: &GlyphContextArena >> GlyphContextArena,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionStep =
    case+ p of
    | ContextSlotVacant() => glyph_substitution_fault(GlyphPassReference())
    | ContextSlot(program, limits) =>
        case+ current.kind of
        | GlyphMissing() => windowed(b, program, limits, m, run, h, o, node, w, arena, remaining)
        | GlyphPresent() =>
            if ot_context_may_start_at(b, program, current.core.glyph) then
                windowed(b, program, limits, m, run, h, o, node, w, arena, remaining)
            else
                glyph_substitution_unchanged(current.links.next)

(* current is the view of node: the subtables only read the run, so it holds for all of them.
   The subtable of the step with left still to take is n - left: they are read in order. *)
fun tables{nb,im:nat | im <= nb}{n,l:nat | l <= n}{gm:nat | gm <= nb} .<l>. (
    left: int(l),
    b: !BufN(nb),
    t: !OtContextSlots(1, im, n, n),
    m: !GlyphMetadataOf(gm),
    run: !GlyphRun(1),
    h: OtLookupInfo(1),
    o: GlyphSubstitutionOptions,
    node: GlyphLinkId,
    current: GlyphView,
    w: !GlyphContextWindow,
    arena: &GlyphContextArena >> GlyphContextArena,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionStep = let
    val+ OtContextSlots(pf, gc | rows, n, filled) = t
in
    if left = 0 then
        glyph_substitution_unchanged(current.links.next)
    else let
        val steps = remaining
    in
        if steps <= 0 then
            glyph_substitution_fault(GlyphPassCapacity())
        else let
            val () = remaining := steps - 1
            val index = n - left
            var loan: OtContextSlotOf(1, im) = ContextSlotVacant()
            val () = array_exch_at<OtContextSlotOf(1,im)>(!rows, i2sz(index), loan)
            val result = query(b, loan, m, run, h, o, node, current, w, arena, remaining)
            val () = array_exch_at<OtContextSlotOf(1,im)>(!rows, i2sz(index), loan)
            val () = ot_context_slot_dispose(loan)
        in
            if result.matched orelse not(glyph_pass_ready(result.status)) then
                result
            else
                tables(left - 1, b, t, m, run, h, o, node, current, w, arena, remaining)
        end
    end
end

implement glyph_substitution_context(b, e, m, run, o, node, w, arena, remaining) =
    case+ e of
    | SubstitutionGraphContext(h, t) => let
            val+ OtContextSlots(pf, gc | rows, n, filled) = t
        in
            tables(n, b, t, m, run, h, o, node, glyph_run_query(run, node), w, arena, remaining)
        end
    | SubstitutionGraphVacant() => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphSingle(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphMultiple(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphAlternate(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphLigature(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphReverse(h, t) => glyph_substitution_fault(GlyphPassReference())

fn opens{nb,im:nat | im <= nb}(
    b: !BufN(nb),
    p: !OtContextSlotOf(1, im),
    glyph: natLte(65535)
):<1> bool =
    case+ p of
    | ContextSlotVacant() => true
    | ContextSlot(program, limits) => ot_context_may_start_at(b, program, glyph)

fun closed{nb,im:nat | im <= nb}{n,l:nat | l <= n} .<l>. (
    left: int(l),
    b: !BufN(nb),
    t: !OtContextSlots(1, im, n, n),
    glyph: natLte(65535)
):<1> bool = let
    val+ OtContextSlots(pf, gc | rows, n, filled) = t
in
    if left = 0 then
        true
    else let
        val index = n - left
        var loan: OtContextSlotOf(1, im) = ContextSlotVacant()
        val () = array_exch_at<OtContextSlotOf(1,im)>(!rows, i2sz(index), loan)
        val open = opens(b, loan, glyph)
        val () = array_exch_at<OtContextSlotOf(1,im)>(!rows, i2sz(index), loan)
        val () = ot_context_slot_dispose(loan)
    in
        if open then
            false
        else
            closed(left - 1, b, t, glyph)
    end
end

fn entry_closed{nb,im:nat | im <= nb}(
    b: !BufN(nb),
    e: !OtSubstitutionGraphEntryOf(im),
    glyph: natLte(65535)
):<1> bool =
    case+ e of
    | SubstitutionGraphContext(h, t) => let
            val+ OtContextSlots(pf, gc | rows, n, filled) = t
        in
            closed(n, b, t, glyph)
        end
    | SubstitutionGraphVacant() => false
    | SubstitutionGraphSingle(h, t) => false
    | SubstitutionGraphMultiple(h, t) => false
    | SubstitutionGraphAlternate(h, t) => false
    | SubstitutionGraphLigature(h, t) => false
    | SubstitutionGraphReverse(h, t) => false

fn lookup_closed{nb,im,n:nat | im <= nb}(
    b: !BufN(nb),
    entries: !OtSubstitutionGraphEntries(im, n, n),
    lookup: natLte(65535),
    glyph: natLte(65535)
):<1> bool = let
    val+ OtSubstitutionGraphEntries(pf, gc | rows, count, filled) = entries
    val l = glyph_substitution_index_below(count, lookup)
in
    if l < 0 then
        false
    else let
        var loan: OtSubstitutionGraphEntryOf(im) = SubstitutionGraphVacant()
        val () = array_exch_at<OtSubstitutionGraphEntryOf(im)>(!rows, i2sz(l), loan)
        val shut = entry_closed(b, loan, glyph)
        val () = array_exch_at<OtSubstitutionGraphEntryOf(im)>(!rows, i2sz(l), loan)
        val () = ot_substitution_graph_entry_dispose(loan)
    in
        shut
    end
end

implement glyph_substitution_context_closed(b, entries, lookup, current) =
    case+ current.kind of
    | GlyphMissing() => false
    | GlyphPresent() => lookup_closed(b, entries, lookup, current.core.glyph)
