#include "data_font/opentype/position_lookup/ot_position_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fun entry{nb:nat}(
    b: !BufN(nb),
    info: OtLayoutInfo,
    glyphs: int,
    index: int
): OtPositionGraphEntryRead(nb) = let
    val child = ot_lookup_span(b, info, index)
in
    case+ child.kind of
    | ChildPresent() => ot_position_graph_entry(b, child.span, glyphs, info.lookupCount)
    | ChildMissing() => GraphEntryRejected(ot_error(OtBounds(), info.lookups))
    | ChildInvalid() => GraphEntryRejected(ot_error(OtBounds(), info.lookups))
end

fun rejected{nb:nat}{n:nat}(
    xs: list_vt(OtPositionGraphEntry(nb), n),
    e: OtPositionGraphEntry(nb),
    error: OtError
): OtPositionGraphBoundRead(nb) = let
    val () = ot_position_graph_entry_dispose(e)
    and () = ot_position_graph_list_dispose(xs)
in
    PositionGraphBoundRejected(error)
end

(* The entries still to read (n) and those read (k) add up to the lookup count (total). *)
fun read{nb:nat}{total,n,k:nat | n + k == total} .<n>. (
    left: int(n),
    b: !BufN(nb),
    info: OtLayoutInfo,
    font: int,
    glyphs: int,
    xs: list_vt(OtPositionGraphEntry(nb), k),
    total: int(total),
    limits: OtContextLimits,
    remaining: llint
): OtPositionGraphBoundRead(nb) =
    if left = 0 then
        PositionGraphBoundAccepted(OtPositionGraphAt(
            font,
            glyphs,
            limits,
            ot_position_graph_entries_make(xs, total)
        ))
    else
        case+ entry(b, info, glyphs, left - 1) of
        | ~GraphEntryRejected(e) => let
                val () = ot_position_graph_list_dispose(xs)
            in
                PositionGraphBoundRejected(e)
            end
        | ~GraphEntryAccepted(e) => let
                val cost = ot_position_graph_entry_bytes(e)
                val next = ot_position_graph_limits(limits, ot_position_graph_entry_limits(e))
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
    glyphs: int
): OtPositionGraphBoundRead(nb) =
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
                println!("event=position_graph_parse status=rejected reason=negative_lookup_count")
        in
            PositionGraphBoundRejected(ot_error(OtBounds(), info.lookups))
        end

implement ot_position_graph_parse_bound{nb}(b, table, font, glyphs) = let
    var info: OtLayoutInfo = ot_layout_info(table)
in
    if font < 0 orelse not(ot_glyph_domain_valid(glyphs)) then
        PositionGraphBoundRejected(ot_error(OtGlyphDomain(), info.span))
    else
        bound(b, info, font, glyphs)
end

(* The graph of the box holds the length of the image it is parsed from. *)
implement ot_position_graph_parse(b, table, font, glyphs) =
    case+ ot_position_graph_parse_bound(b, table, font, glyphs) of
    | ~PositionGraphBoundRejected(e) => PositionGraphRejected(e)
    | ~PositionGraphBoundAccepted(g) => PositionGraphAccepted(OtPositionGraph(bufn_capacity(b), g))
