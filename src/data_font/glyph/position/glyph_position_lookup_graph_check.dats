#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
#include "foundation/arith_strict.hats"

(* Vacant is only the transient placeholder of an array_exch loan; it has no header and is reported as vacant. *)
typedef GraphHeader = @{
    vacant = bool,
    header = OtLookupInfo(2)
}

fun header(entry: !OtPositionGraphEntry): GraphHeader =
    case+ entry of
    | PositionGraphDirect(t) => let
            val+ OtPositionLookup(m, inner) = t
            val+ OtPositionLookupAt(h, a, glyphs, tables) = inner
        in
            @{vacant = false, header = h}
        end
    | PositionGraphContext(h, t) => @{vacant = false, header = h}
    | PositionGraphVacant() => @{
            vacant = true,
            header = @{
                span = @{offset = 0, length = 0},
                action = PosSingle(),
                flags = @{
                    rtl = false,
                    ignoreBase = false,
                    ignoreLigature = false,
                    ignoreMarks = false,
                    useMarkSet = false,
                    attachment = 0
                },
                count = 0,
                markSet = 0
            }
        }

(* The entry at index n - left is the next one: left entries remain of the n. *)
fun check{n,f:nat | f <= n}{gm:nat} .<f>. (
    left: int(f),
    t: !OtPositionGraphEntries(n, n),
    m: !GlyphMetadataOf(gm),
    meta: &GlyphRunMeta
): GlyphPositionStatus = let
    val+ OtPositionGraphEntries(pf, gc | rows, n, filled) = t
in
    if left = 0 then
        PositionReady()
    else let
        val index = n - left
        var loan: OtPositionGraphEntry = PositionGraphVacant()
        val () = array_exch_at<OtPositionGraphEntry>(!rows, i2sz(index), loan)
        val info = header(loan)
        val h = info.header
        val status =
            if info.vacant then
                PositionReference()
            else
                glyph_position_filter_check(m, meta, meta.glyphs, h.flags, h.markSet)
        val () = array_exch_at<OtPositionGraphEntry>(!rows, i2sz(index), loan)
        val () = ot_position_graph_entry_dispose(loan)
    in
        if glyph_position_ready(status) then
            check(left - 1, t, m, meta)
        else
            status
    end
end

implement glyph_position_lookup_graph_validate(g, m, meta) = let
    val+ OtPositionGraph(font, glyphs, limits, entries) = g
    val info = glyph_metadata_info_of(m)
in
    if ine(font, meta.font)
        orelse ine(glyphs, meta.glyphs)
        orelse ine(font, info.font)
        orelse ine(glyphs, info.glyphs)
    then
        PositionDomain()
    else let
        val+ OtPositionGraphEntries(pf, gc | rows, n, filled) = entries
    in
        check(n, entries, m, meta)
    end
end

implement glyph_position_lookup_graph_check(g, m, meta, lookup) = let
    val+ OtPositionGraph(font, glyphs, limits, entries) = g
    val+ OtPositionGraphEntries(pf, gc | rows, n, filled) = entries
in
    if ilt(lookup, 0) orelse ige(lookup, n) then
        PositionReference()
    else
        glyph_position_lookup_graph_validate(g, m, meta)
end
