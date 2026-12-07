#include "data_font/opentype/substitution_graph/ot_substitution_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"

implement ot_substitution_graph_entries_make{m,n}(xs, n) = let
    val (pf, gc | rows) = mem_array_ptr_alloc<OtSubstitutionGraphEntryOf(m)>(i2sz(n))
    val () = array_initize_list_vt<OtSubstitutionGraphEntryOf(m)>(!rows, n, xs)
in
    OtSubstitutionGraphEntries(pf, gc | rows, n, n)
end

implement ot_substitution_graph_entry_dispose(entry) =
    case+ entry of
    | ~SubstitutionGraphVacant() => ()
    | ~SubstitutionGraphSingle(h, t) => ot_single_lookup_dispose_of(t)
    | ~SubstitutionGraphMultiple(h, t) => ot_sequence_lookup_dispose_of(t)
    | ~SubstitutionGraphAlternate(h, t) => ot_sequence_lookup_dispose_of(t)
    | ~SubstitutionGraphLigature(h, t) => ot_ligation_lookup_dispose_of(t)
    | ~SubstitutionGraphReverse(h, t) => ot_reverse_lookup_dispose_of(t)
    | ~SubstitutionGraphContext(h, t) => ot_substitution_contexts_dispose(t)

implement ot_substitution_graph_list_dispose{m,n}(xs) = dispose(xs) where
{
    fun dispose{k:nat} .<k>. (xs: list_vt(OtSubstitutionGraphEntryOf(m), k)): void =
        case+ xs of
        | ~list_vt_nil() => ()
        | ~list_vt_cons(x, tail) => let
                val () = ot_substitution_graph_entry_dispose(x)
            in
                dispose(tail)
            end
}

implement (m: int) array_uninitize$clear<OtSubstitutionGraphEntryOf(m)>(i, x) = let
    val owned = x
in
    ot_substitution_graph_entry_dispose(owned)
end

implement ot_substitution_graph_entries_dispose{m,n,i}(t) = let
    val+ ~OtSubstitutionGraphEntries(pf, gc | rows, n, i) = t
    val () = array_uninitize<OtSubstitutionGraphEntryOf(m)>(!rows, i2sz(n))
in
    mem_array_ptr_free<OtSubstitutionGraphEntryOf(m)>(pf, gc | rows, i2sz(n))
end

implement ot_substitution_graph_dispose_of(g) = let
    val+ ~OtSubstitutionGraphAt(font, glyphs, limits, entries) = g
in
    ot_substitution_graph_entries_dispose(entries)
end

implement ot_substitution_graph_dispose(g) = let
    val+ ~OtSubstitutionGraph(image, font, glyphs, limits, entries) = g
in
    ot_substitution_graph_entries_dispose(entries)
end
