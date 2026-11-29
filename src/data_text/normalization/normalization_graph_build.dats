#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "data_text/normalization/normalization_hangul.sats"
staload "data_text/normalization/normalization_graph.sats"
staload "data_text/normalization/normalization_graph_build.sats"
staload "data_text/normalization/normalization_graph_values.sats"

fun mapping_edge(
    draft: !NormalizationDraft,
    graph: !NormalizationGraph,
    parent: int,
    mapped: int
): void = let
    val cp = normalization_draft_mapping(draft, mapped)
    val child = normalization_draft_find(draft, cp)
in
    if ige(child, 0) then
        norm_graph_add(graph, child, parent)
    else let
        val row = normalization_draft_row(draft, parent)
        val value = normalization_leaf_info(cp)
    in
        normalization_draft_update(draft, parent, normalization_graph_accumulate(row, value))
    end
end

fun edges{n:nat} .<n>. (
    n: int(n),
    draft: !NormalizationDraft,
    graph: !NormalizationGraph,
    parent: int,
    mapped: int
): void =
    if n = 0 then
        ()
    else let
        val () = mapping_edge(draft, graph, parent, mapped)
    in
        edges(n - 1, draft, graph, parent, iadd(mapped, 1))
    end

(* false: the row's stored mapping count is negative (not a draft the source parser makes). *)
fun build_row(draft: !NormalizationDraft, graph: !NormalizationGraph, i: int): bool = let
    val row = normalization_draft_row(draft, i)
    val () = normalization_draft_update(draft, i, normalization_graph_initial(row))
    val count = airlock_int(row.count)
in
    if count < 0 then
        false
    else let
        val () = edges(count, draft, graph, i, row.offset)
    in
        if igt(norm_graph_pending(graph, i), 0) then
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

fun build{n:nat} .<n>. (
    n: int(n),
    draft: !NormalizationDraft,
    graph: !NormalizationGraph,
    i: int
): bool =
    if n = 0 then
        true
    else (
        if build_row(draft, graph, i) then
            build(n - 1, draft, graph, iadd(i, 1))
        else
            false
    )

fun propagate_edge(
    draft: !NormalizationDraft,
    graph: !NormalizationGraph,
    edge: int,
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

(* false: an edge chain or the queue outran its bound (a cycle): the graph is rejected. *)
fun propagate{n:nat} .<n>. (
    n: int(n),
    draft: !NormalizationDraft,
    graph: !NormalizationGraph,
    edge: int,
    value: NormalizationRow
): bool =
    if ilt(edge, 0) then
        true
    else if n = 0 then
        false
    else let
        val () = propagate_edge(draft, graph, edge, value)
    in
        propagate(n - 1, draft, graph, norm_graph_next(graph, edge), value)
    end

fun queue{n:nat} .<n>. (
    n: int(n),
    draft: !NormalizationDraft,
    graph: !NormalizationGraph
): bool = let
    val node = norm_graph_pop(graph)
in
    if ilt(node, 0) then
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

fun lengths_valid{n:nat} .<n>. (n: int(n), draft: !NormalizationDraft, i: int): bool =
    if n = 0 then
        true
    else let
        val row = normalization_draft_row(draft, i)
    in
        igt(row.canonical, 0)
            andalso igt(row.compatibility, 0)
            andalso lengths_valid(n - 1, draft, iadd(i, 1))
    end

implement normalization_draft_graph(draft) = let
    val n = normalization_draft_count(draft)
    val graph = norm_graph_make(n, normalization_draft_mappings(draft))
    val built = build(n, draft, graph, 0)
    val queued = built andalso queue(n + 1, draft, graph)
    val complete =
        queued
            andalso norm_graph_valid(graph)
            andalso ieq(norm_graph_processed(graph), n)
            andalso lengths_valid(n, draft, 0)
    val () = norm_graph_dispose(graph)
in
    complete andalso normalization_draft_valid(draft)
end
