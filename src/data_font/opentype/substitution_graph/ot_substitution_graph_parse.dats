#include "data_font/opentype/substitution_graph/ot_substitution_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fun entry{nb:nat}(
    b: !BufN(nb),
    info: OtLayoutInfo,
    glyphs: OtGlyphCount,
    index: int
): OtSubstitutionGraphEntryRead(nb) = let
    val child = ot_lookup_span(b, info, index)
in
    case+ child.kind of
    | ChildPresent() => ot_substitution_graph_entry(b, child.span, glyphs, info.lookupCount)
    | ChildMissing() => SubGraphEntryRejected(ot_error(OtBounds(), info.lookups))
    | ChildInvalid() => SubGraphEntryRejected(ot_error(OtBounds(), info.lookups))
end

fun rejected{nb,n:nat}(
    xs: list_vt(OtSubstitutionGraphEntryOf(nb), n),
    e: OtSubstitutionGraphEntryOf(nb),
    error: OtError
): OtSubstitutionGraphBoundRead(nb) = let
    val () = ot_substitution_graph_entry_dispose(e)
    and () = ot_substitution_graph_list_dispose(xs)
in
    SubstitutionGraphBoundRejected(error)
end

(* The entries still to read (n) and those read (k) add up to the lookup count (total). The graph is
   bound to the image it is parsed from: its length is the one m every entry holds. *)
fun read{nb:nat}{total,n,k:nat | n + k == total} .<n>. (
    left: int(n),
    b: !BufN(nb),
    info: OtLayoutInfo,
    font: int,
    glyphs: OtGlyphCount,
    xs: list_vt(OtSubstitutionGraphEntryOf(nb), k),
    total: int(total),
    limits: OtContextLimits,
    remaining: llint
): OtSubstitutionGraphBoundRead(nb) =
    if left = 0 then
        SubstitutionGraphBoundAccepted(OtSubstitutionGraphAt(
            font,
            glyphs,
            limits,
            ot_substitution_graph_entries_make(xs, total)
        ))
    else
        case+ entry(b, info, glyphs, left - 1) of
        | ~SubGraphEntryRejected(e) => let
                val () = ot_substitution_graph_list_dispose(xs)
            in
                SubstitutionGraphBoundRejected(e)
            end
        | ~SubGraphEntryAccepted(e) => let
                val cost = ot_substitution_graph_entry_bytes(e)
                val next =
                    ot_substitution_graph_limits(limits, ot_substitution_graph_entry_limits(e))
            in
                if cost > remaining then
                    rejected(xs, e, ot_error(OtCapacity(), info.lookups))
                else
                    read(
                        left - 1,
                        b,
                        info,
                        font,
                        glyphs,
                        list_vt_cons(e, xs),
                        total,
                        next,
                        remaining - cost
                    )
            end

(* The stored layout descriptor is bound to this image once (spans inside it, the lookup count a
   uint16): the count it yields is a natural number the type knows. A descriptor that is not
   inside the image is rejected visibly. *)
fun bound{nb:nat}(
    b: !BufN(nb),
    info: &OtLayoutInfo,
    font: int,
    glyphs: OtGlyphCount
): OtSubstitutionGraphBoundRead(nb) =
    case+ ot_layout_info_bind(b, info) of
    | ~Some_vt(layout) => let
            val n = layout.lookupCount
        in
            read(
                n,
                b,
                info,
                font,
                glyphs,
                list_vt_nil(),
                n,
                @{back = 0, input = 1, look = 0},
                g0int2int_int_llint(OT_WORK_BUDGET)
            )
        end
    | ~None_vt() => let
            val () =
                println!("event=substitution_graph status=rejected reason=negative_lookup_count")
        in
            SubstitutionGraphBoundRejected(ot_error(OtBounds(), info.span))
        end

fun domain_rejected{nb:nat}(info: &OtLayoutInfo): OtSubstitutionGraphBoundRead(nb) =
    SubstitutionGraphBoundRejected(ot_error(OtGlyphDomain(), info.span))

(* The one gate of the plain glyph count of the graph: a count outside 1..65535 is a glyph-domain
   rejection, otherwise every entry is parsed with the count and its range. *)
implement ot_substitution_graph_parse_bound{nb}(b, table, font, glyphs0) = let
    var info: OtLayoutInfo = ot_layout_info(table)
    val glyphs = ot_glyph_domain_of(glyphs0)
in
    if font < 0 then
        domain_rejected{nb}(info)
    else if glyphs > 0 then
        bound(b, info, font, glyphs)
    else
        domain_rejected{nb}(info)
end

(* The graph of the box holds the length of the image it is parsed from. *)
implement ot_substitution_graph_parse(b, table, font, glyphs) =
    case+ ot_substitution_graph_parse_bound(b, table, font, glyphs) of
    | ~SubstitutionGraphBoundRejected(e) => SubstitutionGraphRejected(e)
    | ~SubstitutionGraphBoundAccepted(g) => let
            val+ ~OtSubstitutionGraphAt(font, glyphs, limits, entries) = g
        in
            SubstitutionGraphAccepted(OtSubstitutionGraph(
                bufn_capacity(b),
                font,
                glyphs,
                limits,
                entries
            ))
        end
