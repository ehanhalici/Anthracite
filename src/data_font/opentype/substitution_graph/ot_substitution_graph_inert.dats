#include "data_font/opentype/substitution_graph/ot_substitution_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fn inert{m:nat}(entry: !OtSubstitutionGraphEntryOf(m)):<> [i:nat | i <= 1] int(i) =
    case+ entry of
    | SubstitutionGraphMultiple(h, t) => if ot_multiple_lookup_inert_of(h, t) then 1 else 0
    | SubstitutionGraphVacant() => 0
    | SubstitutionGraphSingle(h, t) => 0
    | SubstitutionGraphAlternate(h, t) => 0
    | SubstitutionGraphLigature(h, t) => 0
    | SubstitutionGraphReverse(h, t) => 0
    | SubstitutionGraphContext(h, t) => 0

(* The entries below left still to count, from the last down. *)
fun counted{m,n,l,c:nat | l + c <= n; n <= SZ_MAX} .<l>. (
    left: int(l),
    t: !OtSubstitutionGraphEntries(m, n, n),
    count: int(c)
):<1> Nat = let
    val+ OtSubstitutionGraphEntries(pf, gc | rows, n, filled) = t
in
    if left = 0 then
        count
    else let
        val at = left - 1
        var loan: OtSubstitutionGraphEntryOf(m) = SubstitutionGraphVacant()
        val () = array_exch_at<OtSubstitutionGraphEntryOf(m)>(!rows, i2sz(at), loan)
        val one = inert(loan)
        val () = array_exch_at<OtSubstitutionGraphEntryOf(m)>(!rows, i2sz(at), loan)
        val () = ot_substitution_graph_entry_dispose(loan)
    in
        counted(at, t, count + one)
    end
end

implement ot_substitution_graph_inert(graph) = let
    val+ OtSubstitutionGraphAt(font, glyphs, limits, entries) = graph
    val+ OtSubstitutionGraphEntries(pf, gc | rows, n, filled) = entries
in
    counted(n, entries, 0)
end
