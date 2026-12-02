#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "data_text/normalization/normalization_hangul.sats"
staload "data_text/normalization/normalization_graph.sats"
staload "data_text/normalization/normalization_graph_build.sats"
staload "data_text/normalization/normalization_graph_values.sats"

fn mapping_edge{p,k:int}(
    draft: !NormalizationDraft,
    graph: !NormalizationGraph,
    parent: int(p),
    mapped: int(k)
): void = let
    val cp = normalization_draft_mapping(draft, mapped)
    val child = normalization_draft_find(draft, cp)
in
    if child >= 0 then
        norm_graph_add(graph, child, parent)
    else let
        val row = normalization_draft_row(draft, parent)
        val value = normalization_leaf_info_of(cp)
    in
        normalization_draft_update(draft, parent, normalization_graph_accumulate(row, value))
    end
end

(* The mapping words [mapped, finish) of the parent's span (finish is its offset + count, at most
   the draft's mapping count: a word outside the mappings sets the draft's invalid flag). *)
fun edges{p,k,f:nat | k <= f} .<f-k>. (
    draft: !NormalizationDraft,
    graph: !NormalizationGraph,
    parent: int(p),
    mapped: int(k),
    finish: int(f)
): void =
    if mapped >= finish then
        ()
    else let
        val () = mapping_edge(draft, graph, parent, mapped)
    in
        edges(draft, graph, parent, finish - ((finish - mapped) - 1), finish)
    end

(* false: the row's stored mapping span is not a span (a negative offset or count, or an end past
   the largest int; not a draft the source parser makes). *)
fn build_row{i:nat}(draft: !NormalizationDraft, graph: !NormalizationGraph, i: int(i)): bool = let
    val row = normalization_draft_row(draft, i)
    val () = normalization_draft_update(draft, i, normalization_graph_initial(row))
    val offset = normalization_draft_offset(draft, i)
    val count = normalization_draft_span(draft, i)
in
    if offset < 0 then
        false
    else if count < 0 then
        false
    else if count > 2147483647 - offset then
        false
    else let
        val () = edges(draft, graph, i, offset, offset + count)
    in
        if norm_graph_pending(graph, i) > 0 then
            true
        else let
            val final = normalization_graph_finish(normalization_draft_row(draft, i))
            val () = normalization_draft_update(draft, i, final)
            val () = norm_graph_push(graph, i)
        in
            true
        end
    end
end

fun build{n,i:nat | i <= n; 36 * n <= SZ_MAX} .<n-i>. (
    n: int(n),
    draft: !NormalizationDraft,
    graph: !NormalizationGraph,
    i: int(i)
): bool =
    if i >= n then
        true
    else if build_row(draft, graph, i) then
        build(n, draft, graph, i + 1)
    else
        false

fn propagate_edge{k:int}(
    draft: !NormalizationDraft,
    graph: !NormalizationGraph,
    edge: int(k),
    value: NormalizationRow
): void = let
    val parent = norm_graph_target(graph, edge)
    val row = normalization_draft_row(draft, parent)
    val next = normalization_graph_accumulate(row, value)
    val ready = norm_graph_complete_dependency(graph, parent)
    val stored =
        if ready then
            normalization_graph_finish(next)
        else
            next
    val () = normalization_draft_update(draft, parent, stored)
in
    if ready then
        norm_graph_push(graph, parent)
    else
        ()
end

(* false: an edge chain outran its bound (a cycle): the graph is rejected. *)
fun propagate{n:nat}{k:int} .<n>. (
    n: int(n),
    draft: !NormalizationDraft,
    graph: !NormalizationGraph,
    edge: int(k),
    value: NormalizationRow
): bool =
    if edge < 0 then
        true
    else if n = 0 then
        false
    else let
        val () = propagate_edge(draft, graph, edge, value)
    in
        propagate(n - 1, draft, graph, norm_graph_next(graph, edge), value)
    end

(* false: the queue outran its bound (a cycle): the graph is rejected. *)
fun queue{n:nat} .<n>. (
    n: int(n),
    draft: !NormalizationDraft,
    graph: !NormalizationGraph
): bool = let
    val node = norm_graph_pop(graph)
in
    if node < 0 then
        true
    else if n = 0 then
        false
    else let
        val value = normalization_draft_row(draft, node)
        val edge = norm_graph_head(graph, node)
        val settled = propagate(normalization_draft_mappings(draft) + 1, draft, graph, edge, value)
    in
        if settled then
            queue(n - 1, draft, graph)
        else
            false
    end
end

fun lengths_valid{n,i:nat | i <= n; 36 * n <= SZ_MAX} .<n-i>. (
    n: int(n),
    draft: !NormalizationDraft,
    i: int(i)
): bool =
    if i >= n then
        true
    else let
        val row = normalization_draft_row(draft, i)
    in
        igt(row.canonical, 0)
            andalso igt(row.compatibility, 0)
            andalso lengths_valid(n, draft, i + 1)
    end

implement normalization_draft_graph(draft) = let
    val n = normalization_draft_count(draft)
    val graph = norm_graph_make(n, normalization_draft_mappings(draft))
    val built = build(n, draft, graph, 0)
    val queued = built andalso queue(n + 1, draft, graph)
    val complete =
        queued
            andalso norm_graph_valid(graph)
            andalso norm_graph_processed(graph) = n
            andalso lengths_valid(n, draft, 0)
    val () = norm_graph_dispose(graph)
in
    complete andalso normalization_draft_valid(draft)
end
