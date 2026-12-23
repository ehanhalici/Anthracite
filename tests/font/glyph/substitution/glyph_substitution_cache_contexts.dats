#include "font/glyph/substitution/glyph_substitution_cache_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"

fun inspect(g: !OtSubstitutionGraph, which: ContextFixture): Nat = let
    val+ OtSubstitutionGraph(image, graph) = g
    val+ OtSubstitutionGraphAt(font, glyphs, limits, entries) = graph
    val+ OtSubstitutionGraphEntries(pf, gc | rows, count, filled) = entries
    val chained =
        case+ context_fixture_mode(which) of
        | ContextPlain() => false
        | ContextChained() => true
    val ok =
        ieq(font, 3)
            andalso ieq(glyphs, 128)
            andalso ieq(count, 3)
            andalso ieq(limits.input, 2)
            andalso ieq(limits.back, if chained then 2 else 0)
            andalso ieq(limits.look, if chained then 2 else 0)
in
    if ok then 0 else 1
end

fun check(which: ContextFixture): Nat = let
    val p = context_fixture(which)
    val words =
        case+ context_fixture_mode(which) of
        | ContextPlain() => "0005 0000 0001 0008"
        | ContextChained() => "0006 0000 0001 0008"
    var root: Buf = ot_fixture_words(words)
    val () = ot_fixture_append_tail(root, p)
    val second = ot_fixture_words("0001 0000 0001 0008 0001 0006 0001 0001 0001 0005")
    val third = ot_fixture_words("0001 0000 0000")
    val b = substitution_cache_fixture(root, second, third)
    val error = (
        case+ substitution_cache_parse(b) of
        | ~SubstitutionGraphRejected(e) => 1
        | ~SubstitutionGraphAccepted(g) => let
                val checked = inspect(g, which)
                val () = ot_substitution_graph_dispose(g)
            in
                checked
            end
    ): Nat
    val () = buf_free(b)
    and () = buf_free(root)
    and () = buf_free(p)
    and () = buf_free(second)
    and () = buf_free(third)
in
    error
end

(* The lookups the graph keeps without their subtables, for a Multiple lookup of the given words between two
   plain ones; ~1 when the graph is rejected. *)
fun inert_of(multiple: string): int = let
    val first = ot_fixture_words("0001 0000 0000")
    val second = ot_fixture_words(multiple)
    val third = ot_fixture_words("0001 0000 0001 0008 0001 0006 0001 0001 0001 0005")
    val b = substitution_cache_fixture(first, second, third)
    val count = (
        case+ substitution_cache_parse(b) of
        | ~SubstitutionGraphRejected(e) => ~1
        | ~SubstitutionGraphAccepted(g) => let
                val+ OtSubstitutionGraph(image, graph) = g
                val inert = ot_substitution_graph_inert(graph)
                val () = ot_substitution_graph_dispose(g)
            in
                inert
            end
    ): int
    val () = buf_free(b)
    and () = buf_free(first)
    and () = buf_free(second)
    and () = buf_free(third)
in
    count
end

(* An empty sequence makes the lookup a deletion, which the graph keeps and tells; one with a glyph does not. *)
fun deleting(): Nat = let
    val deletes = inert_of("0002 0000 0001 0008 0001 0008 0001 000E 0001 0001 0005 0000")
    val replaces = inert_of("0002 0000 0001 0008 0001 0008 0001 000E 0001 0001 0005 0001 0006")
in
    test_miss(ieq(deletes, 1)) + test_miss(ieq(replaces, 0))
end

implement substitution_cache_contexts() =
    deleting()
        + check(PlainGlyph())
        + check(PlainClass())
        + check(PlainCoverage())
        + check(ChainGlyph())
        + check(ChainClass())
        + check(ChainCoverage())
