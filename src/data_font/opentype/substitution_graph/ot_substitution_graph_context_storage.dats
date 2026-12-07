#include "data_font/opentype/substitution_graph/ot_substitution_graph_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"

implement ot_substitution_contexts_make{m,n}(xs, n) = let
    val (pf, gc | rows) = mem_array_ptr_alloc<OtSubstitutionContextOf(m)>(i2sz(n))
    val () = array_initize_list_vt<OtSubstitutionContextOf(m)>(!rows, n, xs)
in
    OtSubstitutionContexts(pf, gc | rows, n, n)
end

implement ot_substitution_context_dispose(slot) =
    case+ slot of
    | ~SubstitutionContextVacant() => ()
    | ~SubstitutionContext(program, limits) => ot_context_dispose_of(program)

implement ot_substitution_context_list_dispose{m,n}(xs) = dispose(xs) where
{
    fun dispose{k:nat} .<k>. (xs: list_vt(OtSubstitutionContextOf(m), k)): void =
        case+ xs of
        | ~list_vt_nil() => ()
        | ~list_vt_cons(x, tail) => let
                val () = ot_substitution_context_dispose(x)
            in
                dispose(tail)
            end
}

implement (m: int) array_uninitize$clear<OtSubstitutionContextOf(m)>(i, x) = let
    val owned = x
in
    ot_substitution_context_dispose(owned)
end

implement ot_substitution_contexts_dispose{m,n,i}(t) = let
    val+ ~OtSubstitutionContexts(pf, gc | rows, n, i) = t
    val () = array_uninitize<OtSubstitutionContextOf(m)>(!rows, i2sz(n))
in
    mem_array_ptr_free<OtSubstitutionContextOf(m)>(pf, gc | rows, i2sz(n))
end
