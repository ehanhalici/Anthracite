#include "data_font/glyph/pass/glyph_pass_reverse_internal.hats"

implement glyph_reverse_window_status(s) =
    case+ s of
    | WindowReady() => GlyphPassApplied()
    | WindowSkipped() => GlyphPassApplied()
    | WindowDomain() => GlyphPassDomain()
    | WindowReference() => GlyphPassReference()
    | WindowCapacity() => GlyphPassCapacity()

fun slot_match{nb,lm:nat | lm <= nb}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    slot: !OtReverseSlotOf(lm),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphWindowSelection,
    node: GlyphNode(n),
    w: !GlyphContextWindow,
    remaining: &int >> int
): GlyphReverseMatch =
    case+ slot of
    | ReverseSlotVacantAt() => @{status = GlyphPassReference(), matched = false, glyph = 0}
    | ReverseSlotAt(t) => let
            val span = glyph_window_gather_limits(
                b,
                m,
                s,
                meta,
                o,
                node,
                w,
                ot_reverse_slot_of_limits(slot),
                remaining
            )
            val r = glyph_window_reverse_match{nb,lm}(b, t, w, span)
        in
            @{
                status = glyph_reverse_window_status(span.status),
                matched = r.matched,
                glyph = r.glyph
            }
        end

fun read{nb,lm:nat | lm <= nb}{n,k,i:nat | i < k}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    rows: !OtReverseSlots(lm, k),
    index: int(i),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphWindowSelection,
    node: GlyphNode(n),
    w: !GlyphContextWindow,
    remaining: &int >> int
): GlyphReverseMatch = let
    var slot: OtReverseSlotOf(lm) = ReverseSlotVacantAt()
    val () = ot_reverse_slots_exchange(rows, index, slot)
    val r = slot_match{nb,lm}(b, slot, m, s, meta, o, node, w, remaining)
    val () = ot_reverse_slots_exchange(rows, index, slot)
    val () = ot_reverse_slot_of_dispose(slot)
in
    r
end

(* The table row of the step with left rows still to try is k - left. *)
fun query{nb,lm:nat | lm <= nb}{n,k,r:nat | r <= k}{gm:nat | gm <= nb} .<r>. (
    left: int(r),
    b: !BufN(nb),
    rows: !OtReverseSlots(lm, k),
    count: int(k),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    o: GlyphWindowSelection,
    node: GlyphNode(n),
    w: !GlyphContextWindow,
    remaining: &int >> int
): GlyphReverseMatch =
    if left = 0 then
        @{status = GlyphPassApplied(), matched = false, glyph = 0}
    else if ile(remaining, 0) then
        @{status = GlyphPassCapacity(), matched = false, glyph = 0}
    else let
        val () = remaining := isub(remaining, 1)
        val r = read{nb,lm}(b, rows, count - left, m, s, meta, o, node, w, remaining)
    in
        case+ r.status of
        | GlyphPassDomain() => r
        | GlyphPassReference() => r
        | GlyphPassCapacity() => r
        | GlyphPassApplied() =>
            if r.matched then
                r
            else
                query(left - 1, b, rows, count, m, s, meta, o, node, w, remaining)
    end

implement glyph_reverse_query_bound{nb,lm}(b, t, m, s, meta, selection, node, w, remaining) = let
    val+ OtReverseLookupAt(h, glyphs, limits, rows) = t
    val+ OtReverseSlots(pf, gc | address, count) = rows
in
    query{nb,lm}(
        count,
        b,
        rows,
        count,
        m,
        s,
        meta,
        @{flags = h.flags, set = h.markSet, selection = selection},
        node,
        w,
        remaining
    )
end

fun image_log(): GlyphReverseMatch = let
    val () = gsub_reverse_image_refused()
in
    @{status = GlyphPassApplied(), matched = false, glyph = 0}
end

(* The lookup was bound to the first lm bytes of its image: read with fewer, it is a logged miss. *)
fun checked{nb,lm:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    lm: int(lm),
    t: !OtReverseLookupOf(lm),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection,
    node: GlyphNode(n),
    w: !GlyphContextWindow,
    remaining: &int >> int
): GlyphReverseMatch =
    if gsub_reverse_image_fits(b, lm) then
        glyph_reverse_query_bound{nb,lm}(b, t, m, s, meta, selection, node, w, remaining)
    else
        image_log()

implement glyph_reverse_query(b, t, m, s, meta, selection, node, w, remaining) = let
    val+ OtReverseLookup(lm, inner) = t
in
    checked(b, lm, inner, m, s, meta, selection, node, w, remaining)
end
