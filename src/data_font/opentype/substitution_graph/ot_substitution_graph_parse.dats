#include "data_font/opentype/substitution_graph/ot_substitution_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fn entry{nb,m:nat}{lo,ll,lc,i:nat | lo + ll <= m; m <= nb; lc <= 65535; 2 + 2 * lc <= ll; i < lc}(
    b: !BufN(nb),
    ls: OtSpanAt(lo, ll),
    glyphs: OtGlyphCount,
    lc: int(lc),
    index: int(i)
):<1> OtSubstitutionGraphEntryRead(nb) = let
    val child = ot_lookup_span_of{nb,m}(b, ls, lc, index)
in
    case+ child.kind of
    | ChildPresent() => ot_substitution_graph_entry(b, child.span, glyphs, lc)
    | ChildMissing() => SubGraphEntryRejected(ot_error(OtBounds(), ls))
    | ChildInvalid() => SubGraphEntryRejected(ot_error(OtBounds(), ls))
end

fn rejected{nb,n:nat}(
    xs: list_vt(OtSubstitutionGraphEntryOf(nb), n),
    e: OtSubstitutionGraphEntryOf(nb),
    error: OtError
):<1> OtSubstitutionGraphBoundRead(nb) = let
    val () = ot_substitution_graph_entry_dispose(e)
    and () = ot_substitution_graph_list_dispose(xs)
in
    SubstitutionGraphBoundRejected(error)
end

(* The entries still to read (n) and those read (k) add up to the lookup count (total). The graph is
   bound to the image it is parsed from: its length is the one m every entry holds. *)
fun read
    {nb,m:nat}
    {lo,ll,total,n,k:nat |
        lo + ll <= m;
        m <= nb;
        total <= 65535;
        2 + 2 * total <= ll;
        n + k == total
    }
    .<n>.
(
    left: int(n),
    b: !BufN(nb),
    ls: OtSpanAt(lo, ll),
    font: int,
    glyphs: OtGlyphCount,
    xs: list_vt(OtSubstitutionGraphEntryOf(nb), k),
    total: int(total),
    limits: OtContextLimits,
    remaining: MemBytes
):<1> OtSubstitutionGraphBoundRead(nb) =
    if left = 0 then
        SubstitutionGraphBoundAccepted(OtSubstitutionGraphAt(
            font,
            glyphs,
            limits,
            ot_substitution_graph_entries_make(xs, total)
        ))
    else
        case+ entry{nb,m}(b, ls, glyphs, total, left - 1) of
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
                    rejected(xs, e, ot_error(OtCapacity(), ls))
                else
                    read{nb,m}(
                        left - 1,
                        b,
                        ls,
                        font,
                        glyphs,
                        list_vt_cons(e, xs),
                        total,
                        next,
                        llint_sub(remaining, cost)
                    )
            end

(* The stored layout descriptor is bound to the first m bytes of the image by its type (spans inside it,
   the lookup count a uint16): the count is a natural number the type knows. *)
fn bound{nb,m:nat}{lo,ll,lc:nat | lo + ll <= m; m <= nb; lc <= 65535; 2 + 2 * lc <= ll}(
    b: !BufN(nb),
    ls: OtSpanAt(lo, ll),
    lc: int(lc),
    font: int,
    glyphs: OtGlyphCount
):<1> OtSubstitutionGraphBoundRead(nb) =
    read{nb,m}(
        lc,
        b,
        ls,
        font,
        glyphs,
        list_vt_nil(),
        lc,
        @{back = 0, input = 1, look = 0},
        g1int2int_int_llint(OT_WORK_BUDGET)
    )

(* The one gate of the plain glyph count of the graph: a count outside 1..65535 is a glyph-domain
   rejection, otherwise every entry is parsed with the count and its range. *)
implement ot_substitution_graph_parse_bound{nb,m}(b, table, font, glyphs0) = let
    val info = ot_layout_table_info(table)
    val span = info.span
    val ls = info.lookups
    val lc = info.lookupCount
    val glyphs = ot_glyph_domain_of(glyphs0)
in
    if font < 0 then
        SubstitutionGraphBoundRejected(ot_error(OtGlyphDomain(), span))
    else if glyphs > 0 then
        bound{nb,m}(b, ls, lc, font, glyphs)
    else
        SubstitutionGraphBoundRejected(ot_error(OtGlyphDomain(), span))
end
