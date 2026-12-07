#include "data_font/opentype/position_lookup/ot_position_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "data_font/opentype/position/gpos_image_bind.sats"

implement ot_position_graph_entries_make{m,n}(xs, n) = let
    val (pf, gc | rows) = mem_array_ptr_alloc<OtPositionGraphEntry(m)>(i2sz(n))
    val () = array_initize_list_vt<OtPositionGraphEntry(m)>(!rows, n, xs)
in
    OtPositionGraphEntries(pf, gc | rows, n, n)
end

implement ot_position_graph_entry_dispose(entry) =
    case+ entry of
    | ~PositionGraphVacant() => ()
    | ~PositionGraphDirect(t) => ot_position_lookup_dispose_of(t)
    | ~PositionGraphContext(h, t) => ot_position_contexts_dispose(t)

implement ot_position_graph_list_dispose{m,n}(xs) = dispose(xs) where
{
    fun dispose{n:nat} .<n>. (xs: list_vt(OtPositionGraphEntry(m), n)): void =
        case+ xs of
        | ~list_vt_nil() => ()
        | ~list_vt_cons(x, tail) => let
                val () = ot_position_graph_entry_dispose(x)
            in
                dispose(tail)
            end
}

implement (m: int) array_uninitize$clear<OtPositionGraphEntry(m)>(i, x) = let
    val owned = x
in
    ot_position_graph_entry_dispose(owned)
end

implement ot_position_graph_entries_dispose{m,n,i}(t) = let
    val+ ~OtPositionGraphEntries(pf, gc | rows, n, i) = t
    val () = array_uninitize<OtPositionGraphEntry(m)>(!rows, i2sz(n))
in
    mem_array_ptr_free<OtPositionGraphEntry(m)>(pf, gc | rows, i2sz(n))
end

implement ot_position_graph_dispose_of(g) = let
    val+ ~OtPositionGraphAt(font, glyphs, limits, entries) = g
in
    ot_position_graph_entries_dispose(entries)
end

implement ot_position_graph_dispose(g) = let
    val+ ~OtPositionGraph(m, inner) = g
    val+ ~OtPositionGraphAt(font, glyphs, limits, entries) = inner
in
    ot_position_graph_entries_dispose(entries)
end

implement ot_position_graph_fits(b, m) = m <= bufn_capacity(b)

implement ot_position_graph_refused() = gpos_image_refused()
