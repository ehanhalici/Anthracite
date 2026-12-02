#include "data_font/opentype/substitution_graph/ot_substitution_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fun entry{nb:nat}(
    b: !BufN(nb),
    info: OtLayoutInfo,
    glyphs: int,
    index: int
): OtSubstitutionGraphEntryRead = let
    val child = ot_lookup_span(b, info, index)
in
    case+ child.kind of
    | ChildPresent() => ot_substitution_graph_entry(b, child.span, glyphs, info.lookupCount)
    | ChildMissing() => SubGraphEntryRejected(ot_error(OtBounds(), info.lookups))
    | ChildInvalid() => SubGraphEntryRejected(ot_error(OtBounds(), info.lookups))
end

fun rejected{n:nat}(
    xs: list_vt(OtSubstitutionGraphEntry, n),
    e: OtSubstitutionGraphEntry,
    error: OtError
): OtSubstitutionGraphRead = let
    val () = ot_substitution_graph_entry_dispose(e)
    and () = ot_substitution_graph_list_dispose(xs)
in
    SubstitutionGraphRejected(error)
end

(* The entries still to read (n) and those read (k) add up to the lookup count (total). *)
fun read{nb:nat}{total,n,k:nat | n + k == total} .<n>. (
    left: int(n),
    b: !BufN(nb),
    info: OtLayoutInfo,
    font: int,
    glyphs: int,
    xs: list_vt(OtSubstitutionGraphEntry, k),
    total: int(total),
    limits: OtContextLimits,
    remaining: llint
): OtSubstitutionGraphRead =
    if left = 0 then
        SubstitutionGraphAccepted(OtSubstitutionGraph(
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
                SubstitutionGraphRejected(e)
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
    glyphs: int
): OtSubstitutionGraphRead =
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
            SubstitutionGraphRejected(ot_error(OtBounds(), info.span))
        end

implement ot_substitution_graph_parse(b, table, font, glyphs) = let
    var info: OtLayoutInfo = ot_layout_info(table)
in
    if font < 0 orelse not(ot_glyph_domain_valid(glyphs)) then
        SubstitutionGraphRejected(ot_error(OtGlyphDomain(), info.span))
    else
        bound(b, info, font, glyphs)
end
