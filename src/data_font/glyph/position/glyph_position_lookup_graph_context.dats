#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
staload "data_font/opentype/context/ot_context_slots.sats"
#include "foundation/arith_strict.hats"

fun matched{n:nat}(
    s: !GlyphStorage(n),
    w: !GlyphContextWindow,
    span: GlyphWindowSpan,
    result: OtContextMatch(2),
    next: GlyphLinkId
):<1> GlyphPositionLookupGraphStep =
    case+ result.outcome of
    | ContextMissed() => glyph_position_lookup_graph_completed(@{
            status = PositionReady(),
            next = next,
            matched = false
        })
    | ContextSetOutside() => glyph_position_lookup_graph_failed(PositionContextSet(), next)
    | ContextRuleOutside() => glyph_position_lookup_graph_failed(PositionContextRule(), next)
    | ContextMatched() => let
            val last = glyph_window_node(w, span, result.inputCount - 1)
        in
            case+ glyph_storage_node(s, last) of
            | @{found = false, at = _} =>
                glyph_position_lookup_graph_failed(PositionReference(), next)
            | @{found = true, at = at} => let
                    val links = glyph_storage_links(s, at)
                in
                    @{
                        kind = GraphNested(),
                        status = PositionReady(),
                        next = links.next,
                        matched = true,
                        context = result
                    }
                end
        end

fn query{nb,im:nat | im <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    slot: !OtContextSlotOf(2, im),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    h: OtLookupInfo(2),
    selection: GlyphSelection,
    node: GlyphNode(n),
    w: !GlyphContextWindow,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPositionLookupGraphStep =
    case+ slot of
    | ContextSlotVacant() => glyph_position_lookup_graph_failed(PositionReference(), ~1)
    | ContextSlot(program, limits) => let
            val links = glyph_storage_links(s, node)
            val options: GlyphWindowSelection = @{
                flags = h.flags,
                set = h.markSet,
                selection = selection
            }
            val span =
                glyph_window_gather_limits(b, m, s, meta, options, node, w, limits, remaining)
        in
            if not(glyph_window_status_valid(span.status)) then
                glyph_position_lookup_graph_failed(
                    glyph_position_lookup_graph_window_status(span.status),
                    links.next
                )
            else
                matched(s, w, span, glyph_window_match_at(b, program, w, span), links.next)
        end

(* The context at index k - left is the next one: left contexts remain of the k. *)
fun tables{nb,im:nat | im <= nb}{n,k,f:nat | f <= k}{gm:nat | gm <= nb} .<f>. (
    left: int(f),
    b: !BufN(nb),
    t: !OtContextSlots(2, im, k, k),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    h: OtLookupInfo(2),
    selection: GlyphSelection,
    node: GlyphNode(n),
    w: !GlyphContextWindow,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphPositionLookupGraphStep = let
    val+ OtContextSlots(pf, gc | rows, k, filled) = t
    val links = glyph_storage_links(s, node)
in
    if left = 0 then
        glyph_position_lookup_graph_completed(@{
            status = PositionReady(),
            next = links.next,
            matched = false
        })
    else let
        val steps = remaining
    in
        if steps <= 0 then
            glyph_position_lookup_graph_failed(PositionCapacity(), links.next)
        else let
            val () = remaining := steps - 1
            val index = k - left
            var loan: OtContextSlotOf(2, im) = ContextSlotVacant()
            val () = array_exch_at<OtContextSlotOf(2,im)>(!rows, i2sz(index), loan)
            val result = query(b, loan, m, s, meta, h, selection, node, w, remaining)
            val () = array_exch_at<OtContextSlotOf(2,im)>(!rows, i2sz(index), loan)
            val () = ot_context_slot_dispose(loan)
        in
            if result.matched orelse not(glyph_position_ready(result.status)) then
                result
            else
                tables(left - 1, b, t, m, s, meta, h, selection, node, w, remaining)
        end
    end
end

implement glyph_position_lookup_graph_context(b, entry, m, s, meta, selection, node, w, remaining) =
    case+ entry of
    | PositionGraphVacant() => glyph_position_lookup_graph_failed(PositionReference(), ~1)
    | PositionGraphDirect(t) => glyph_position_lookup_graph_failed(PositionReference(), ~1)
    | PositionGraphContext(h, t) => let
            val+ OtContextSlots(pf, gc | rows, k, filled) = t
        in
            tables(k, b, t, m, s, meta, h, selection, node, w, remaining)
        end
